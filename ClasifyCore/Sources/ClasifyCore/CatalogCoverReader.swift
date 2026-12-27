/// The covers that Apple's catalog gives library songs, and the rule for what to ask (#1425).
/// Every library song on the iPhone needs one (its own artwork is a `musicKit://` URL), 100
/// songs per request, so a library of 10,000 songs asks about 100 requests. Plain values and an
/// `ask` closure, so the tests count the requests with a fake catalog and never touch the network.

/// A cover's two addresses, for `Track.coverID` and `Track.largeCoverID`.
public struct CatalogCover: Equatable, Sendable {
    public let small: String, large: String
    public init(small: String, large: String) { self.small = small; self.large = large }
}

/// A song as the catalog answers it.
public struct CatalogSong: Equatable, Sendable {
    public let id: String, isrc: String?, album: String?, cover: CatalogCover?
    public init(id: String, isrc: String?, album: String?, cover: CatalogCover?) {
        self.id = id; self.isrc = isrc; self.album = album; self.cover = cover
    }
}

/// What the catalog is asked for: a song's own catalog ID, or else its recording (ISRC), which
/// can be on several releases.
public enum CatalogKey: Hashable, Sendable {
    case id(String), isrc(String)
}

/// The answer to one ask. `complete` is false when a request of it was skipped or failed.
public struct CatalogAnswer: Sendable {
    public let songs: [CatalogSong], complete: Bool
    public init(songs: [CatalogSong], complete: Bool) { self.songs = songs; self.complete = complete }
}

@MainActor
public final class CatalogCoverReader {
    /// A library song that needs a cover: its library ID, its album title and its key.
    public struct Song: Sendable {
        public let id: String, album: String?, key: CatalogKey
        public init(id: String, album: String?, key: CatalogKey) { self.id = id; self.album = album; self.key = key }
    }

    /// By library song ID: the covers, the catalog IDs that an ISRC answer gave (the release with
    /// the song's own album title only), and the songs whose cover the read could not say
    /// (`Track.coverUnknown`).
    public struct Covers: Equatable, Sendable {
        public var covers: [String: CatalogCover] = [:], catalogIDs: [String: String] = [:], unknown: Set<String> = []
    }

    /// One read of keys of one kind (all `.id` or all `.isrc`).
    public typealias Ask = @MainActor ([CatalogKey]) async -> CatalogAnswer

    /// A known cover is asked again once a day, and at the first read of each launch when it comes
    /// from the saved ones. A song that Apple had no cover for is asked again after 10 minutes.
    /// Both only by the quiet check (`recheck`), never while a list waits.
    public nonisolated static let coverGoodFor = 24.0 * 60 * 60
    public nonisolated static let noCoverGoodFor = 10.0 * 60
    /// The quiet check starts this long after a read ended, so the list shows first.
    public nonisolated static let recheckAfter = Duration.seconds(10)

    /// #1425: a first read waits this long for its covers, then gives the names (`coversEarly`),
    /// so a small library looks as before.
    public nonisolated static let coverWait = Duration.seconds(1)

    /// What Apple answered for a key, and when (nil: saved from the last launches, not asked yet).
    private struct Known {
        var songs: [CatalogSong], at: Double?

        func isDue(_ now: Double) -> Bool {
            guard let at else { return true }
            return now - at >= (songs.contains { $0.cover != nil } ? coverGoodFor : noCoverGoodFor)
        }
    }

    /// Memory only, for the app run.
    private var known: [CatalogKey: Known] = [:]
    /// The known keys to ask again, in the order they were found.
    private var due: [CatalogKey] = []
    /// Goes up at each `forget`, so an answer from before a log out is dropped.
    private var generation = 0

    public init() {}

    /// Some known covers wait for the quiet check.
    public var hasDue: Bool { !due.isEmpty }

    /// The covers of `songs`: the known ones, then Apple's answer for the others only. `saved`: a
    /// song's cover saved from the last launches. It counts only for a song with a catalog ID: for
    /// the others the album key must know which release the cover came from (`OutsideAlbumKeys`),
    /// and the saved covers do not say it.
    public func covers(for songs: [Song], saved: (String) -> CatalogCover?, now: Double, ask: Ask) async -> Covers {
        let generation = self.generation
        var answers: [CatalogKey: [CatalogSong]] = [:], ids: [CatalogKey] = [], recordings: [CatalogKey] = []
        var waiting = Set(due)
        for song in songs where answers[song.key] == nil {
            if known[song.key] == nil, case .id(let id) = song.key, let cover = saved(song.id) {
                known[song.key] = Known(songs: [CatalogSong(id: id, isrc: nil, album: nil, cover: cover)], at: nil)
            }
            if let mine = known[song.key] {
                answers[song.key] = mine.songs
                if mine.isDue(now), waiting.insert(song.key).inserted { due.append(song.key) }
            } else {
                answers[song.key] = []
                if case .id = song.key { ids.append(song.key) } else { recordings.append(song.key) }
            }
        }
        var missed: Set<CatalogKey> = []
        for keys in [ids, recordings] where !keys.isEmpty {
            let answer = await ask(keys)
            let found = Self.byKey(answer.songs, asked: keys)
            answers.merge(found) { _, new in new }
            if !answer.complete { missed.formUnion(keys) }
            guard generation == self.generation else { continue }  // a log out meanwhile
            for key in keys where answer.complete || found[key] != nil { keep(found[key] ?? [], for: key, now: now) }
        }
        return Self.match(songs, answers, missed: missed)
    }

    /// Stub: waits for every cover, as `covers` does.
    public func coversEarly(
        for songs: [Song], wait: Duration = coverWait, saved: (String) -> CatalogCover?, now: Double,
        sleep: @escaping @Sendable (Duration) async -> Void = TimeLimit.sleep,
        wanted: @escaping @MainActor () -> [String] = { [] },
        ask: @escaping Ask, land: @escaping @MainActor (_ part: Covers, _ last: Bool) -> Void
    ) async -> (covers: Covers, done: Bool) {
        (await covers(for: songs, saved: saved, now: now, ask: ask), true)
    }

    /// The quiet check: asks again for the known covers that are due, one request of 100 at a time,
    /// and only while no other read is `busy`. It stops at a request that failed (the rest waits
    /// for the check after the next read). Returns how many keys have another cover now.
    public func recheck(now: () -> Double, busy: () -> Bool, sleep: @MainActor (Duration) async -> Void = Retry.sleep,
                        ask: Ask) async -> Int {
        let generation = self.generation
        var changed = 0
        while !due.isEmpty {
            while busy() && !Task.isCancelled { await sleep(.seconds(1)) }
            guard !Task.isCancelled, generation == self.generation else { return changed }
            let ids = due.filter { if case .id = $0 { true } else { false } }
            let keys = Array((ids.isEmpty ? due : ids).prefix(100))
            let answer = await ask(keys)
            guard generation == self.generation, answer.complete else { return changed }
            let found = Self.byKey(answer.songs, asked: keys)
            for key in keys where keep(found[key] ?? [], for: key, now: now()) { changed += 1 }
            let asked = Set(keys)
            due.removeAll { asked.contains($0) }
        }
        return changed
    }

    /// A log out: nothing is known, and an answer asked before it is not kept.
    public func forget() {
        known = [:]
        due = []
        generation += 1
    }

    /// Keeps the answer for `key`. True when it has other pictures than the one known before; the
    /// same pictures on another server or in another order keep the old addresses. Each release of
    /// an ISRC answer is also the answer for its own catalog ID, which its song has from now on.
    @discardableResult
    private func keep(_ songs: [CatalogSong], for key: CatalogKey, now: Double) -> Bool {
        let old = known[key]
        let same = old.map { Self.pictures($0.songs) == Self.pictures(songs) } ?? false
        let songs = same ? old?.songs ?? songs : songs
        known[key] = Known(songs: songs, at: now)
        if case .isrc = key { for song in songs { known[.id(song.id)] = Known(songs: [song], at: now) } }
        return old != nil && !same
    }

    private static func pictures(_ songs: [CatalogSong]) -> [String: String] {
        var pictures: [String: String] = [:]
        for song in songs { if let small = song.cover?.small { pictures[song.id] = OutsideAlbum.picture(small) ?? small } }
        return pictures
    }

    /// The answered songs of each key in `asked`, in the answer's order.
    private static func byKey(_ songs: [CatalogSong], asked: [CatalogKey]) -> [CatalogKey: [CatalogSong]] {
        var answers: [CatalogKey: [CatalogSong]] = [:]
        if case .id = asked.first {
            for song in songs { answers[.id(song.id), default: []].append(song) }
        } else {
            for song in songs { if let isrc = song.isrc { answers[.isrc(isrc), default: []].append(song) } }
        }
        return answers
    }

    /// Gives each song its cover. An ISRC can name the same recording on several releases, so the
    /// release with the song's own album title wins, and only that one gives a catalog ID.
    private static func match(_ songs: [Song], _ answers: [CatalogKey: [CatalogSong]], missed: Set<CatalogKey>) -> Covers {
        var out = Covers()
        for song in songs {
            let found = answers[song.key] ?? []
            var cover: CatalogCover?
            switch song.key {
            case .id:
                cover = found.lazy.compactMap(\.cover).first
            case .isrc:
                let same = found.first { $0.album?.lowercased() == song.album?.lowercased() }
                if let same { out.catalogIDs[song.id] = same.id }
                cover = (same ?? found.first)?.cover
            }
            if let cover { out.covers[song.id] = cover } else if missed.contains(song.key) { out.unknown.insert(song.id) }
        }
        return out
    }
}
