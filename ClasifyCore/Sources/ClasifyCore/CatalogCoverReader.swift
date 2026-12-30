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
    /// and the saved covers do not say it. `own` (#1453): the pictures stored with the songs, for
    /// those with no server cover.
    public func covers(for songs: [Song], saved: (String) -> CatalogCover?, now: Double, own: OwnCovers? = nil,
                       ask: Ask) async -> Covers {
        let read = begin(songs, saved: saved, now: now)
        await askPart(read.open, of: read, now: now, ask: ask)
        let covers = Self.match(songs, read.answers, missed: read.missed)
        return await own?.adding(to: covers) ?? covers
    }

    /// CLA-438: the cover of `song` is known from this run or the last ones, so `covers` gives it with
    /// no ask and no wait. By a catalog ID only: an ISRC's answer must also match the album.
    public func knows(_ song: Song, saved: (String) -> CatalogCover?) -> Bool {
        guard case .id = song.key else { return false }
        if let mine = known[song.key] { return mine.songs.contains { $0.cover != nil } }
        return saved(song.id).map { !LibraryCover.isOne($0.small) } ?? false
    }

    /// #1425 (`Features.listFirst`): `covers`, but it answers after `wait` at the latest, with the
    /// covers known by then; the other songs are `unknown`. The rest goes on by itself: `land` gets
    /// each part as it comes, and `rest` ends with the whole result. `rest` is nil when every cover
    /// came in time. A log out (`forget`) ends it: no more parts, and `rest` gives nil.
    ///
    /// The order: the songs that `wanted` names (asked before each part), then the first song of each
    /// album (its cover is the album's), then the rest in one ask. The first part is one request, so
    /// the first covers come soon; each later one is as many as `Retry.batches` reads in two steps.
    /// `own` (#1453) runs beside it, in the same `wait`, for the songs with no key.
    public func coversEarly(
        for songs: [Song], wait: Duration = coverWait, saved: (String) -> CatalogCover?, now: Double,
        sleep: @escaping @Sendable (Duration) async -> Void = TimeLimit.sleep,
        wanted: @escaping @MainActor () -> [String] = { [] }, own: OwnCovers? = nil,
        ask: @escaping Ask, land: @escaping @MainActor (_ part: Covers) -> Void
    ) async -> (covers: Covers, rest: Task<Covers?, Never>?) {
        let read = begin(songs, saved: saved, now: now)
        let generation = self.generation
        let keyless = own.map { own in Task {
            let found = await own.covers(of: own.keyless(in: songs))
            guard generation == self.generation else { return }
            read.own = found
            if read.namesGiven && !found.isEmpty { land(Covers(covers: found)) }
        } }
        let rest = Task { () -> Covers? in
            guard let all = await askInOrder(songs, read, now: now, wanted: wanted, ask: ask, land: land) else { return nil }
            guard let own else { return all }
            await keyless?.value
            let whole = await own.adding(to: all, keyless: read.own ?? [:], in: songs)
            return generation == self.generation ? whole : nil
        }
        let inTime = (try? await TimeLimit.run(wait, sleep: sleep) { await rest.value }) != nil
        read.namesGiven = true
        if inTime, own != nil, let all = await rest.value { return (all, nil) }
        let names = Self.match(songs, read.answers, missed: read.missed.union(read.open))
        return (own?.soFar(names, keyless: read.own, in: songs) ?? names, inTime ? nil : rest)
    }

    /// One read's answers so far, the keys not asked yet in the songs' order, and those whose
    /// request failed.
    private final class Read {
        var answers: [CatalogKey: [CatalogSong]] = [:], open: [CatalogKey] = [], missed: Set<CatalogKey> = []
        /// The own covers of the songs with no key (`OwnCovers`), nil until they are in.
        var own: [String: CatalogCover]?
        /// `coversEarly` gave the names: what comes now lands.
        var namesGiven = false
    }

    /// The known answers for `songs`, and the keys to ask.
    private func begin(_ songs: [Song], saved: (String) -> CatalogCover?, now: Double) -> Read {
        let read = Read()
        var waiting = Set(due)
        for song in songs where read.answers[song.key] == nil {
            if known[song.key] == nil, case .id(let id) = song.key, let cover = saved(song.id), !LibraryCover.isOne(cover.small) {
                known[song.key] = Known(songs: [CatalogSong(id: id, isrc: nil, album: nil, cover: cover)], at: nil)
            }
            if let mine = known[song.key] {
                read.answers[song.key] = mine.songs
                if mine.isDue(now), waiting.insert(song.key).inserted { due.append(song.key) }
            } else {
                read.answers[song.key] = []
                read.open.append(song.key)
            }
        }
        return read
    }

    /// Asks for `part`, the catalog IDs first, then the recordings, and takes the answers in.
    private func askPart(_ part: [CatalogKey], of read: Read, now: Double, ask: Ask) async {
        let generation = self.generation
        let ids = part.filter { if case .id = $0 { true } else { false } }
        let recordings = part.filter { if case .isrc = $0 { true } else { false } }
        for keys in [ids, recordings] where !keys.isEmpty {
            let answer = await ask(keys)
            let found = Self.byKey(answer.songs, asked: keys)
            read.answers.merge(found) { _, new in new }
            if !answer.complete { read.missed.formUnion(keys) }
            guard generation == self.generation else { continue }  // a log out meanwhile
            for key in keys where answer.complete || found[key] != nil { keep(found[key] ?? [], for: key, now: now) }
        }
        let asked = Set(part)
        read.open.removeAll { asked.contains($0) }
    }

    /// `coversEarly`'s parts, in its order. The whole result, or nil after a log out.
    private func askInOrder(_ songs: [Song], _ read: Read, now: Double, wanted: @MainActor () -> [String], ask: Ask,
                            land: @MainActor (Covers) -> Void) async -> Covers? {
        let generation = self.generation
        var firsts = Self.firstOfEachAlbum(songs, open: Set(read.open)), size = 100
        let keys = Dictionary(songs.map { ($0.id, $0.key) }, uniquingKeysWith: { a, _ in a })
        while !firsts.isEmpty {
            let open = Set(read.open)
            var picked: Set<CatalogKey> = []
            let part = (wanted().compactMap { keys[$0] }.filter { open.contains($0) } + firsts).filter { picked.insert($0).inserted }.prefix(size)
            size = 500  // 1 request alone, then 4 at a time (`Retry.batches`)
            await askPart(Array(part), of: read, now: now, ask: ask)
            guard generation == self.generation else { return nil }
            let asked = Set(part)
            firsts.removeAll { asked.contains($0) }
            if read.namesGiven && !read.open.isEmpty {
                land(Self.match(songs.filter { asked.contains($0.key) }, read.answers, missed: read.missed))
            }
        }
        await askPart(read.open, of: read, now: now, ask: ask)
        return generation == self.generation ? Self.match(songs, read.answers, missed: read.missed) : nil
    }

    /// The key of the first song of each album (by title), for the albums with no known cover.
    private static func firstOfEachAlbum(_ songs: [Song], open: Set<CatalogKey>) -> [CatalogKey] {
        var seen = Set(songs.lazy.filter { !open.contains($0.key) }.map(\.album))
        return songs.filter { seen.insert($0.album).inserted }.map(\.key)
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
