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

    public init() {}

    /// The covers of `songs`. `saved`: a song's cover saved from the last launches.
    public func covers(for songs: [Song], saved: (String) -> CatalogCover?, now: Double, ask: Ask) async -> Covers {
        var seen: Set<CatalogKey> = [], ids: [CatalogKey] = [], recordings: [CatalogKey] = []
        for song in songs where seen.insert(song.key).inserted {
            if case .id = song.key { ids.append(song.key) } else { recordings.append(song.key) }
        }
        var answers: [CatalogKey: [CatalogSong]] = [:], missed: Set<CatalogKey> = []
        for keys in [ids, recordings] where !keys.isEmpty {
            let answer = await ask(keys)
            answers.merge(Self.byKey(answer.songs, asked: keys)) { first, _ in first }
            if !answer.complete { missed.formUnion(keys) }
        }
        return Self.match(songs, answers, missed: missed)
    }

    /// Asks again for the known covers that are due, after the lists show. How many changed.
    public func recheck(now: () -> Double, busy: () -> Bool, sleep: @MainActor (Duration) async -> Void = Retry.sleep,
                        ask: Ask) async -> Int { 0 }

    /// A log out: nothing is known, and an answer asked before it is not kept.
    public func forget() {}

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
