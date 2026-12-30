import Foundation

/// CLA-367 PR 3 (Jason 19:34 JST 12-17, "OK to build I trust you bro"): the iPhone remembers its
/// songs' Apple Music cover IDs between launches, in one file in its Caches folder beside the
/// cover files (`coverIDs.json`). After a restart with no network, a list read has no catalog
/// cover IDs, but the songs keep the ones remembered, and their pictures are still on disk: Cover
/// Flow and the albums show their covers. Only cover addresses that `CoverDisk` keeps and
/// the IDs of own covers (#1453, `LibraryCover`), with the library song IDs they belong to; no
/// names or other library data. The phone only.
///
/// The file is one table: each cover once (`small`, `large`), and each song with the place of
/// its cover. At most `cap` songs: the songs of the lists read most recently stay.
public struct CoverIDTable: Equatable, Sendable, Codable {
    public static let version = 1
    /// At most 20,000 songs: about 1 MB of file for 20,000 songs on 2,000 albums (measured on CI).
    public static let cap = 20_000

    /// The format; a file of another version is not read.
    public private(set) var v = CoverIDTable.version
    /// Each cover once: its small address, and its large one (nil when there is none).
    public private(set) var small: [String] = []
    public private(set) var large: [String?] = []
    /// The songs, in order of keep (first = from the list read most recently), and the place of
    /// each one's cover in `small` and `large`.
    public private(set) var songs: [String] = []
    public private(set) var cover: [Int] = []

    public init() {}

    public var isEmpty: Bool { songs.isEmpty }
    /// How many songs, and how many covers.
    public var songCount: Int { songs.count }
    public var coverCount: Int { small.count }

    /// The song at `i`: its ID and its two cover addresses.
    func entry(_ i: Int) -> (song: String, small: String, large: String?) {
        (songs[i], small[cover[i]], large[cover[i]])
    }

    /// A table whose parts fit together, or nil (the file is then treated as absent).
    var checked: CoverIDTable? {
        guard v == Self.version, small.count == large.count, songs.count == cover.count, songs.count <= Self.cap,
              cover.allSatisfy({ $0 >= 0 && $0 < small.count }) else { return nil }
        return self
    }

    /// Builds a table, each song once, each cover once, at most `cap` songs.
    struct Builder {
        private(set) var table = CoverIDTable()
        private var place: [String: Int] = [:]  // small address -> its place
        private var songs: Set<String> = []
        let cap: Int
        init(cap: Int = CoverIDTable.cap) { self.cap = cap }
        var full: Bool { table.songs.count >= cap }

        /// Adds a song with its covers; false when it was there already or the table is full.
        @discardableResult
        mutating func add(_ song: String, small: String, large: String?) -> Bool {
            guard !full, songs.insert(song).inserted else { return false }
            let i: Int
            if let known = place[small] {
                i = known
            } else {
                i = table.small.count
                place[small] = i
                table.small.append(small)
                table.large.append(large)
            }
            table.songs.append(song)
            table.cover.append(i)
            return true
        }
    }
}

/// The remembered cover IDs in the store, by song (`.coverIDsRemembered`). Only songs whose read
/// could not say their cover (`Track.coverUnknown`) take them (`AppState.keepingKnownCovers`).
struct RememberedCoverIDs: Equatable, Sendable {
    let table: CoverIDTable
    /// Song ID -> its place in `table`.
    let place: [String: Int]

    init(_ table: CoverIDTable = CoverIDTable()) {
        self.table = table
        var place: [String: Int] = [:]
        place.reserveCapacity(table.songCount)
        for (i, song) in table.songs.enumerated() where place[song] == nil { place[song] = i }
        self.place = place
    }

    /// The song's two cover addresses, when remembered.
    func covers(of song: String) -> (small: String, large: String?)? {
        guard let i = place[song] else { return nil }
        let e = table.entry(i)
        return (e.small, e.large)
    }

    static func == (a: RememberedCoverIDs, b: RememberedCoverIDs) -> Bool { a.table == b.table }
}

extension AppState {
    /// CLA-367 PR 3: the remembered cover IDs from the last launches (`.coverIDsRemembered`).
    /// Build 131: a song's remembered cover addresses, for the library's playlist covers.
    public func rememberedCover(of song: String) -> (small: String, large: String?)? {
        rememberedCoverIDs.covers(of: song)
    }

    var rememberedCoverIDs: RememberedCoverIDs {
        get { coverIDsBox.value }
        set { coverIDsBox.value = newValue }
    }

    /// The table to keep in the file, made again from the store each time:
    /// 1. the songs of the read lists, the list read most recently first (`readAt`);
    /// 2. the songs from outside the library (`extraTracks`), newest first;
    /// 3. the remembered songs that no read of this launch named, in their order.
    /// A song is named once. A song that a read answered with no cover is named with none, so
    /// a remembered cover ID of it is dropped; a song whose cover the read could not find
    /// (`coverUnknown`) leaves the remembered one in place. Only covers that `CoverDisk` keeps, and own covers.
    /// At most `cap` songs: the first ones in this order stay.
    public func coverIDsToRemember(cap: Int = CoverIDTable.cap) -> CoverIDTable {
        var b = CoverIDTable.Builder(cap: cap)
        var named: Set<String> = []
        func keeps(_ cover: String) -> Bool { CoverDisk.keeps(cover) || LibraryCover.isOne(cover) }
        func take(_ t: Track) {
            if t.coverID == nil && t.coverUnknown { return }  // not answered: the remembered one may stay
            guard named.insert(t.id).inserted else { return }
            guard let small = t.coverID, keeps(small) else { return }
            b.add(t.id, small: small, large: t.largeCoverID.flatMap { keeps($0) ? $0 : nil })
        }
        let lists = library.indices.filter { loadedTracks.contains(library[$0].id) || !library[$0].tracks.isEmpty }
        let order = lists.sorted { a, b in
            let (x, y) = (readAt[library[a].id] ?? -.infinity, readAt[library[b].id] ?? -.infinity)
            return x != y ? x > y : a < b
        }
        for i in order {
            for t in library[i].tracks { take(t); if b.full { return b.table } }
        }
        for t in extraTracks.reversed() { take(t); if b.full { return b.table } }
        let old = rememberedCoverIDs.table
        for i in old.songs.indices where !named.contains(old.songs[i]) {
            let e = old.entry(i)
            named.insert(e.song)
            b.add(e.song, small: e.small, large: e.large)
            if b.full { break }
        }
        return b.table
    }
}

/// When the iPhone writes the file (`CoverIDFile`): only after a read answered (`readAt`
/// changed), only when the table changed, at most once per `every` seconds, and once more when
/// the app leaves the front. A sign-out removes it. Plain rules, so they test on Linux.
public struct CoverIDWrites: Sendable {
    public static let every: Double = 60

    public enum Step: Equatable, Sendable {
        case none
        case write(CoverIDTable)
        case remove
    }

    private var readsSeen: [String: Double]?
    /// #1425: `CoverReads.ended` at the last look.
    private var endedSeen = 0
    private var written: CoverIDTable?
    private var writtenAt = -Double.infinity
    private var pending: CoverIDTable?
    private var wasSignedIn = false
    /// The launch read of the file has ended (found, absent or not decoding). Codex on #988:
    /// before it, a table built from the store lacks the remembered songs, so no write.
    private var launchDone = false
    /// A sign-out came after the launch read began: its table must not come in.
    public private(set) var signedOutSinceStart = false

    public init() {}

    /// The launch read ended, with the table in the file (nil: none, or it did not decode). The
    /// same table is not written again. The next look builds the table again, now with the
    /// remembered songs in the store.
    public mutating func launchRead(_ table: CoverIDTable?) {
        launchDone = true
        if let table, written == nil { written = table }
        readsSeen = nil
    }

    /// One look at the store (the app's beat, and `leaving` when the app leaves the front).
    public mutating func step(_ s: AppState, now: Double, leaving: Bool = false) -> Step {
        guard s.signedIn else {
            guard wasSignedIn else { return .none }  // the stored login check at launch keeps the file
            wasSignedIn = false
            signedOutSinceStart = true
            readsSeen = nil; written = nil; pending = nil; writtenAt = -.infinity
            return .remove
        }
        wasSignedIn = true
        guard launchDone else { return .none }  // the reads that came first are looked at after it
        // #1425: while the covers of a first read still come, a look only each time the app leaves
        // the front. The last of them gives one look; a part gives none.
        let changed = s.readAt != readsSeen || s.coverReads.ended != endedSeen
        if s.coverReads.running.isEmpty ? changed : leaving {
            readsSeen = s.readAt
            endedSeen = s.coverReads.ended
            let table = s.coverIDsToRemember()
            if table == written {
                pending = nil
            } else if table.isEmpty {
                // Codex on #988: every remembered song lost its cover. An empty table replaces a
                // file with songs, so the cleared IDs do not come back; it never replaces no file.
                pending = written?.isEmpty == false ? table : nil
            } else {
                pending = table
            }
        }
        guard let table = pending, leaving || now - writtenAt >= Self.every else { return .none }
        pending = nil
        written = table
        writtenAt = now
        return .write(table)
    }
}

/// The file itself: `coverIDs.json`, read once at launch, written whole (to a new file that then
/// takes the old one's place), removed at a sign-out. An actor, so the work runs off the main
/// actor and one write ends before the next. Each call gives its play log line: counts, sizes
/// and times only.
public actor CoverIDFile {
    public static let name = "coverIDs.json"
    public nonisolated let url: URL

    public init(url: URL) { self.url = url }

    /// The file in the app's Caches folder, beside the cover files, or nil when there is none.
    public static func inCaches() -> CoverIDFile? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return CoverIDFile(url: caches.appendingPathComponent(name))
    }

    /// The table, or nil when there is no file or it does not decode (then it is as absent).
    public func read() -> (table: CoverIDTable?, line: String) {
        let started = ContinuousClock.now
        guard let data = try? Data(contentsOf: url) else { return (nil, "cover IDs file: none") }
        guard let table = (try? JSONDecoder().decode(CoverIDTable.self, from: data))?.checked else {
            return (nil, "cover IDs file: did not decode, \(Self.kb(data.count)) KB")
        }
        return (table, "cover IDs file: read " + Self.counts(table, bytes: data.count, since: started))
    }

    /// Writes the table whole; the old file stays if the write fails.
    public func write(_ table: CoverIDTable) -> String {
        let started = ContinuousClock.now
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .withoutEscapingSlashes  // addresses as they are, not "\/"
            let data = try encoder.encode(table)
            try data.write(to: url, options: .atomic)
            return "cover IDs file: wrote " + Self.counts(table, bytes: data.count, since: started)
        } catch {
            return "cover IDs file: write failed"
        }
    }

    public func remove() -> String {
        try? FileManager.default.removeItem(at: url)
        return "cover IDs file: removed at sign-out"
    }

    static func counts(_ table: CoverIDTable, bytes: Int, since started: ContinuousClock.Instant) -> String {
        "\(table.songCount) songs, \(table.coverCount) covers, \(kb(bytes)) KB, \(PlayLog.ms(since: started)) ms"
    }

    static func kb(_ bytes: Int) -> Int { (bytes + 999) / 1000 }
}
