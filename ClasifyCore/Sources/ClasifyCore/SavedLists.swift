import Foundation

/// Saved library lists (Jason 15:34 JST 12-19, "yes do this"): the iPhone keeps the library lists
/// it shows in one file in its Caches folder (`lists.json`), so the next launch shows them at
/// once, and the launch reads then replace them. This file holds the model, the write rules and
/// the file; the iPhone app reads and writes it (`PhoneSavedLists`).
///
/// The file is one value: each cover address once, each album once, each artist once, each song
/// once (with the places of its cover, album and artists), and the lists in the store's order
/// (`AppState.library`, also the playlist list's read order), each with the places of its songs.
/// A list with no songs (`s == nil`) was not read: only its name, count and covers are kept.
/// Not kept: `Track.missing` and `Track.coverUnknown` (state of one read), tokens, account data.
public struct SavedLists: Equatable, Sendable, Codable {
    public static let version = 1
    /// At most 20,000 songs, as `CoverIDTable.cap`.
    public static let cap = 20_000
    /// At most this many account keys (the watch reads 50 playlists and 50 songs).
    public static let keyCap = 100

    /// A song: its fields, and the places of its covers, album and artists. Short keys keep the
    /// file small.
    public struct Song: Hashable, Sendable, Codable {
        var i: String, t: String, a: String, d: Double
        var c: Int?, l: Int?, b: Int?, k: Int?, n: Int?, r: [Int]?
    }
    public struct Album: Hashable, Sendable, Codable { var i: String, n: String, a: String? }
    public struct Artist: Hashable, Sendable, Codable { var i: String, n: String }
    /// A list: the `Playlist` fields, and its songs' places (nil: not read).
    public struct List: Equatable, Sendable, Codable {
        var i: String, n: String, k: Int, c: String?, l: String?, f: Bool?
        var s: [Int]?
    }

    /// The format; a file of another version is not read.
    public private(set) var v = SavedLists.version
    public private(set) var covers: [String] = []
    public private(set) var albums: [Album] = []
    public private(set) var artists: [Artist] = []
    public private(set) var songs: [Song] = []
    public private(set) var lists: [List] = []
    /// PR 3 (CTO point 1): the account watch's keys of this account's library ("p:" and "s:"
    /// library IDs, at most 100), so the next launch checks the account at once. Optional, so a
    /// file written before has none.
    public private(set) var w: [String]?

    public init() {}

    public var isEmpty: Bool { lists.isEmpty }
    public var listCount: Int { lists.count }
    /// The lists kept with their songs.
    public var readCount: Int { lists.reduce(0) { $0 + ($1.s == nil ? 0 : 1) } }
    public var songCount: Int { songs.count }
    public var coverCount: Int { covers.count }
    /// The account keys kept in the file (`AccountCheck`), or nil.
    public var accountKeys: Set<String>? { w.map(Set.init) }

    /// The lists as the store holds them, in order, and the IDs of the lists kept with songs.
    public struct Restored: Equatable, Sendable {
        public var lists: [Playlist]
        public var read: Set<String>
    }

    public func restored() -> Restored {
        var read: Set<String> = []
        let out = lists.map { list -> Playlist in
            let tracks = list.s.map { $0.map(track) } ?? []
            if list.s != nil { read.insert(list.i) }
            return Playlist(id: list.i, name: list.n, tracks: tracks, trackCount: list.k, coverID: list.c,
                            largeCoverID: list.l, coverFromSong: list.f ?? false)
        }
        return Restored(lists: out, read: read)
    }

    func track(_ i: Int) -> Track {
        let s = songs[i]
        let album = s.b.map { albums[$0] }.map { ClasifyCore.Album(id: $0.i, name: $0.n, artist: $0.a) }
        return Track(id: s.i, title: s.t, artist: s.a, duration: s.d, coverID: s.c.map { covers[$0] }, album: album,
                     disc: s.k, number: s.n, largeCoverID: s.l.map { covers[$0] },
                     artists: (s.r ?? []).map { ArtistRef(id: artists[$0].i, name: artists[$0].n) })
    }

    /// The songs kept for the list `id`, or nil when it is not kept with songs.
    func tracks(of id: String) -> [Track]? {
        lists.first { $0.i == id }?.s.map { $0.map(track) }
    }

    /// A value whose parts fit together, or nil (the file is then treated as absent).
    var checked: SavedLists? {
        func fits(_ i: Int?, _ count: Int) -> Bool { i.map { $0 >= 0 && $0 < count } ?? true }
        guard v == Self.version, songs.count <= Self.cap, (w?.count ?? 0) <= Self.keyCap, Set(lists.map(\.i)).count == lists.count,
              songs.allSatisfy({ s in
                  fits(s.c, covers.count) && fits(s.l, covers.count) && fits(s.b, albums.count)
                      && (s.r ?? []).allSatisfy { fits($0, artists.count) }
              }),
              lists.allSatisfy({ ($0.s ?? []).allSatisfy { fits($0, songs.count) } }) else { return nil }
        return self
    }

    /// The value to keep in the file.
    /// - `lists`: the store's lists, in order (`AppState.library`, the lists to keep only).
    /// - `read`: the lists a read answered in this launch.
    /// - `fullRead`: false for a list whose newest answer came with catalog parts skipped (no
    ///   network). Such a list keeps its entry in `old` (or has no songs when it has none there).
    /// - A list not read in this launch keeps its songs from `old` too (never written from file
    ///   data that no read answered).
    /// - `newest`: when each list was read (`AppState.readAt`). Past `cap` songs, the lists read
    ///   most recently stay whole; a list that does not fit is kept with no songs.
    /// Name, count and covers of each list always come from `lists`.
    public static func build(_ lists: [Playlist], read: Set<String>, fullRead: (String) -> Bool = { _ in true },
                             newest: [String: Double] = [:], old: SavedLists? = nil, cap: Int = cap,
                             keys: Set<String>? = nil) -> SavedLists {
        var songsOf: [String: [Track]] = [:]
        for p in lists {
            if read.contains(p.id) && fullRead(p.id) {
                songsOf[p.id] = p.tracks
            } else if let kept = old?.tracks(of: p.id) {
                songsOf[p.id] = kept
            }
        }
        let order = lists.indices.filter { songsOf[lists[$0].id] != nil }.sorted { a, b in
            let (x, y) = (newest[lists[a].id] ?? -.infinity, newest[lists[b].id] ?? -.infinity)
            return x != y ? x > y : a < b
        }
        var b = Builder()
        var places: [String: [Int]] = [:]
        for i in order {
            let id = lists[i].id
            guard let tracks = songsOf[id], places[id] == nil, b.fits(tracks, cap: cap) else { continue }
            places[id] = tracks.map { b.add($0) }
        }
        b.value.lists = lists.map { p in
            List(i: p.id, n: p.name, k: p.trackCount, c: p.coverID, l: p.largeCoverID,
                 f: p.coverFromSong ? true : nil, s: places[p.id])
        }
        let kept = keys.flatMap { $0.isEmpty ? nil : $0 }.map { $0.sorted() } ?? old?.w  // an empty read keeps the old base
        b.value.w = kept.map { Array($0.prefix(Self.keyCap)) }
        return b.value
    }

    /// Builds the tables, each cover, album, artist and song once.
    struct Builder {
        var value = SavedLists()
        private var coverAt: [String: Int] = [:]
        private var albumAt: [Album: Int] = [:]
        private var artistAt: [Artist: Int] = [:]
        private var songAt: [Song: Int] = [:]
        /// Each added song by its fields, so `fits` counts new songs with no copy (CTO on #1069).
        private var known: Set<Key> = []

        /// A track's kept fields (not `missing`, not `coverUnknown`), as the file keeps them.
        struct Key: Hashable {
            let id: String, title: String, artist: String, duration: Double
            let coverID: String?, largeCoverID: String?, album: ClasifyCore.Album?, disc: Int?, number: Int?
            let artists: [String]
            init(_ t: Track) {
                (id, title, artist, duration) = (t.id, t.title, t.artist, t.duration)
                (coverID, largeCoverID, album, disc, number) = (t.coverID, t.largeCoverID, t.album, t.disc, t.number)
                artists = t.artists.flatMap { [$0.id, $0.name] }
            }
        }

        /// The song as the file keeps it (its cover, album and artists join their tables).
        private mutating func song(_ t: Track) -> Song {
            Song(i: t.id, t: t.title, a: t.artist, d: t.duration, c: t.coverID.map { cover($0) },
                 l: t.largeCoverID.map { cover($0) },
                 b: t.album.map { album(Album(i: $0.id, n: $0.name, a: $0.artist)) },
                 k: t.disc, n: t.number,
                 r: t.artists.isEmpty ? nil : t.artists.map { artist(Artist(i: $0.id, n: $0.name)) })
        }

        private mutating func cover(_ c: String) -> Int {
            if let i = coverAt[c] { return i }
            coverAt[c] = value.covers.count; value.covers.append(c); return value.covers.count - 1
        }
        private mutating func album(_ a: Album) -> Int {
            if let i = albumAt[a] { return i }
            albumAt[a] = value.albums.count; value.albums.append(a); return value.albums.count - 1
        }
        private mutating func artist(_ a: Artist) -> Int {
            if let i = artistAt[a] { return i }
            artistAt[a] = value.artists.count; value.artists.append(a); return value.artists.count - 1
        }

        /// The song's place, added when it is new.
        mutating func add(_ t: Track) -> Int {
            known.insert(Key(t))
            let s = song(t)
            if let i = songAt[s] { return i }
            songAt[s] = value.songs.count; value.songs.append(s); return value.songs.count - 1
        }

        /// True when the songs of one list, with the songs kept already, stay within `cap`. It
        /// counts the new songs by their fields and adds nothing.
        func fits(_ tracks: [Track], cap: Int) -> Bool {
            if value.songs.count + tracks.count <= cap { return true }
            var new: Set<Key> = []
            for t in tracks {
                let key = Key(t)
                guard !known.contains(key), new.insert(key).inserted else { continue }
                if value.songs.count + new.count > cap { return false }
            }
            return true
        }
    }
}

/// When the iPhone writes the file (`SavedListsFile`), as `CoverIDWrites`: only after a read
/// answered (`readAt` changed), only when the lists changed, at most once per `every` seconds,
/// and once more when the app leaves the front. Not before the launch read of the file ended. A
/// sign-out or a new account removes it. Plain rules, so they test on Linux.
public struct SavedListWrites: Sendable {
    public static let every: Double = 60

    public enum Why: Equatable, Sendable { case signOut, newAccount }

    public enum Step: Equatable, Sendable {
        case none
        /// A read answered: build the lists (off the main actor, PR 3) and give them to
        /// `built(_:generation:now:leaving:)` with this generation.
        case build(generation: Int)
        case write(SavedLists)
        case remove(Why)
    }

    private var readsSeen: [String: Double]?
    private var written: SavedLists?
    private var writtenAt = -Double.infinity
    private var pending: SavedLists?
    private var wasSignedIn = false
    private var launchDone = false
    /// The file was removed once because the launch ended signed out.
    private var removedSignedOut = false
    /// Grows at each sign-out and new account: a build from before is dropped.
    private var generation = 0

    public init() {}

    /// The launch read ended, with the lists in the file (nil: none, or it did not decode). The
    /// same lists are not written again.
    public mutating func launchRead(_ lists: SavedLists?) {
        launchDone = true
        if let lists, written == nil { written = lists }
        readsSeen = nil
    }

    /// One look at the store, with the build done at once (tests; the app builds off the main
    /// actor with the two steps below).
    public mutating func step(signedIn: Bool, readAt: [String: Double], now: Double, leaving: Bool = false,
                              loginChecked: Bool = false, build: () -> SavedLists) -> Step {
        let look = self.step(signedIn: signedIn, readAt: readAt, now: now, leaving: leaving, loginChecked: loginChecked)
        guard case .build(generation: let generation) = look else { return look }
        return built(build(), generation: generation, now: now, leaving: leaving)
    }

    /// One look at the store (the app's beat, and `leaving` when the app leaves the front).
    /// `.build` when a read answered since the last look. `loginChecked`: the launch's check of
    /// the stored login has ended (`AppState.restoring` is over).
    public mutating func step(signedIn: Bool, readAt: [String: Double], now: Double, leaving: Bool = false,
                              loginChecked: Bool = false) -> Step {
        guard signedIn else {
            guard wasSignedIn else {
                // The stored login check at launch keeps the file while it runs. CTO on #1069: a
                // launch that ends signed out removes it, so no other account's lists stay.
                guard loginChecked, !removedSignedOut else { return .none }
                removedSignedOut = true
                forget()
                return .remove(.signOut)
            }
            wasSignedIn = false
            forget()
            return .remove(.signOut)
        }
        wasSignedIn = true
        guard launchDone else { return .none }
        // Codex on #1069: no read answered yet (also right after the launch read): the lists in
        // the store are not read data, so nothing is built and the file stays.
        guard !readAt.isEmpty else { return .none }
        if readAt != readsSeen {
            readsSeen = readAt
            return .build(generation: generation)
        }
        return due(now: now, leaving: leaving)
    }

    /// A build was due while one ran: the next look builds again.
    public mutating func buildLater() { readsSeen = nil }

    /// The lists built for `.build(generation:)`. A build from before a sign-out or a new
    /// account is dropped.
    public mutating func built(_ lists: SavedLists, generation: Int, now: Double, leaving: Bool = false) -> Step {
        guard generation == self.generation, wasSignedIn else { return .none }
        if lists == written {
            pending = nil
        } else if lists.isEmpty {
            pending = written?.isEmpty == false ? lists : nil  // empty replaces a file, never no file
        } else {
            pending = lists
        }
        return due(now: now, leaving: leaving)
    }

    private mutating func due(now: Double, leaving: Bool) -> Step {
        guard let lists = pending, leaving || now - writtenAt >= Self.every else { return .none }
        pending = nil
        written = lists
        writtenAt = now
        return .write(lists)
    }

    /// The first library read shares no song with the file: another account. The file goes; the
    /// next read writes the new lists.
    public mutating func newAccount() -> Step {
        forget()
        return .remove(.newAccount)
    }

    private mutating func forget() {
        readsSeen = nil; written = nil; pending = nil; writtenAt = -.infinity; generation += 1
    }
}

/// The file itself: `lists.json` in the Caches folder, read once at launch, written whole (to a
/// new file that then takes the old one's place), removed at a sign-out or a new account. An
/// actor, so the work runs off the main actor. Each call gives its play log line: counts, sizes
/// and times only.
public actor SavedListsFile {
    public static let name = "lists.json"
    public nonisolated let url: URL

    public init(url: URL) { self.url = url }

    /// The file in the app's Caches folder, beside the cover files, or nil when there is none.
    public static func inCaches() -> SavedListsFile? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return SavedListsFile(url: caches.appendingPathComponent(name))
    }

    /// The lists, or nil when there is no file or it does not decode (then it is as absent).
    public func read() -> (lists: SavedLists?, line: String) {
        let started = ContinuousClock.now
        guard let data = try? Data(contentsOf: url) else { return (nil, "saved lists file: none") }
        guard let lists = (try? JSONDecoder().decode(SavedLists.self, from: data))?.checked else {
            return (nil, "saved lists file: did not decode, \(CoverIDFile.kb(data.count)) KB")
        }
        return (lists, "saved lists file: read " + Self.counts(lists, bytes: data.count, since: started))
    }

    /// Writes the lists whole; the old file stays if the write fails.
    public func write(_ lists: SavedLists) -> String {
        let started = ContinuousClock.now
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .withoutEscapingSlashes
            let data = try encoder.encode(lists)
            try data.write(to: url, options: .atomic)
            return "saved lists file: wrote " + Self.counts(lists, bytes: data.count, since: started)
        } catch {
            return "saved lists file: write failed"
        }
    }

    /// The saved lists are off: a file from an earlier build goes, unread. Nil when there is none.
    public func removeLeftOver() -> String? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        try? FileManager.default.removeItem(at: url)
        return "saved lists file: removed, saved lists off (\(CoverIDFile.kb(bytes)) KB)"
    }

    public func remove(_ why: SavedListWrites.Why) -> String {
        try? FileManager.default.removeItem(at: url)
        return why == .signOut ? "saved lists file: removed at sign-out" : "saved lists file: removed, new account"
    }

    static func counts(_ lists: SavedLists, bytes: Int, since started: ContinuousClock.Instant) -> String {
        "\(lists.readCount) of \(lists.listCount) lists, \(lists.songCount) songs, \(lists.coverCount) covers, "
            + "\(CoverIDFile.kb(bytes)) KB, \(PlayLog.ms(since: started)) ms"
    }
}
