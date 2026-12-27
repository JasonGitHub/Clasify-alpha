import Synchronization

/// CLA-250 (CTO on #756): the album lists that Albums and Cover Flow build from the library and
/// the All list, made at their first use and kept until an input changes. With a few hundred
/// albums each list takes milliseconds, and the skins read them many times a frame. `AppState`
/// puts in a new, empty box when `library`, `artists`, `artistsLoaded`, `words`, `songsScope` or
/// `coverFlowShows` changes (their `didSet`), so a list never outlives its inputs, and a copy of
/// the state never sees another copy's lists. Also the Artists rows and the All list by artist (step E). Memory only. A heap box, so the state stays small. Two boxes are
/// always equal: they hold nothing but lists made from the state's own fields.
final class AlbumListCache: Sendable, Equatable {
    private struct Lists {
        var outside: [Track]?
        var outsideByAlbum: [String: [Track]]?
        var libraryByAlbum: [String: [Track]]?
        var albums: [Album]?
        var coverFlow: [Album]?
        var artistRows: [Playlist]?
        var allByArtist: [String: [Track]]?
        var coverFlowIndex: [String: Int]?
        var albumJoins: [String: String]?
        var artPool: [Track]?
        var libraryJoins: [String: LibraryJoin.Join]?
        var movedEntries: [String: String?] = [:]
        /// Smooth moves C1: `albumCovers` and `albumLargeCovers`.
        var covers: [String: String]?
        var largeCovers: [String: String]?
        /// CLA-365: each list's downloaded songs, while the lists show downloaded music only.
        var downloaded: [String: [Track]] = [:]
        /// CLA-406: `AppState.artistAlbums`, by artist ID.
        var artistAlbums: [String: [Album]] = [:]
    }
    private let lists = Mutex(Lists())
    /// CLA-308: a number new for each box, so a reader outside the store can tell that an input
    /// of the lists changed (a new box) without comparing the lists. It only grows.
    let generation = AlbumListCache.next.add(1, ordering: .relaxed).newValue
    private static let next = Atomic<Int>(0)

    /// Tests (way A, PR 4): the album and Cover Flow lists are built (a prepared landing built them).
    var warmed: Bool { lists.withLock { $0.albums != nil && $0.coverFlow != nil } }

    /// CLA-365: `AppState.tracks(in:)` offline, by list ID.
    func downloaded(_ id: String, _ make: () -> [Track]) -> [Track] {
        if let kept = lists.withLock({ $0.downloaded[id] }) { return kept }
        let made = ListBuilds.time("downloaded", make)
        lists.withLock { $0.downloaded[id] = made }
        return made
    }
    /// `outsideTracks`.
    func outside(_ make: () -> [Track]) -> [Track] {
        if let kept = lists.withLock({ $0.outside }) { return kept }
        let made = ListBuilds.time("outside", make)
        lists.withLock { $0.outside = made }
        return made
    }
    /// `outsideTracks` by album ID, each album's songs in the All list's order.
    func outsideByAlbum(_ make: () -> [String: [Track]]) -> [String: [Track]] {
        if let kept = lists.withLock({ $0.outsideByAlbum }) { return kept }
        let made = ListBuilds.time("outside by album", make)
        lists.withLock { $0.outsideByAlbum = made }
        return made
    }
    /// `albumsList`'s songs by album ID, in the list's order.
    func libraryByAlbum(_ make: () -> [String: [Track]]) -> [String: [Track]] {
        if let kept = lists.withLock({ $0.libraryByAlbum }) { return kept }
        let made = ListBuilds.time("library by album", make)
        lists.withLock { $0.libraryByAlbum = made }
        return made
    }
    /// `albums`.
    func albums(_ make: () -> [Album]) -> [Album] {
        if let kept = lists.withLock({ $0.albums }) { return kept }
        let made = ListBuilds.time("albums", make)
        lists.withLock { $0.albums = made }
        return made
    }
    /// `coverFlowAlbums`.
    func coverFlow(_ make: () -> [Album]) -> [Album] {
        if let kept = lists.withLock({ $0.coverFlow }) { return kept }
        let made = ListBuilds.time("cover flow", make)
        lists.withLock { $0.coverFlow = made }
        return made
    }

    /// `artistRows` (CLA-250 step E).
    func artistRows(_ make: () -> [Playlist]) -> [Playlist] {
        if let kept = lists.withLock({ $0.artistRows }) { return kept }
        let made = ListBuilds.time("artist rows", make)
        lists.withLock { $0.artistRows = made }
        return made
    }

    /// CLA-406: `artistAlbums(_:)`, by artist ID.
    func artistAlbums(_ id: String, _ make: () -> [Album]) -> [Album] {
        if let kept = lists.withLock({ $0.artistAlbums[id] }) { return kept }
        let made = ListBuilds.time("artist albums", make)
        lists.withLock { $0.artistAlbums[id] = made }
        return made
    }

    /// The All list's songs by artist name key (CLA-250 step E, `outsideArtistSongs`).
    func allByArtist(_ make: () -> [String: [Track]]) -> [String: [Track]] {
        if let kept = lists.withLock({ $0.allByArtist }) { return kept }
        let made = ListBuilds.time("all by artist", make)
        lists.withLock { $0.allByArtist = made }
        return made
    }

    /// CLA-257: `coverFlowAlbums`' places by album ID.
    func coverFlowIndex(_ make: () -> [String: Int]) -> [String: Int] {
        if let kept = lists.withLock({ $0.coverFlowIndex }) { return kept }
        let made = ListBuilds.time("cover flow index", make)
        lists.withLock { $0.coverFlowIndex = made }
        return made
    }

    /// CLA-257: the library albums by their join key (`Album.joinKey`).
    func albumJoins(_ make: () -> [String: String]) -> [String: String] {
        if let kept = lists.withLock({ $0.albumJoins }) { return kept }
        let made = ListBuilds.time("album joins", make)
        lists.withLock { $0.albumJoins = made }
        return made
    }

    /// CLA-340: the library albums that show as an outside album (`libraryJoins`).
    func libraryJoins(_ make: () -> [String: LibraryJoin.Join]) -> [String: LibraryJoin.Join] {
        if let kept = lists.withLock({ $0.libraryJoins }) { return kept }
        let made = ListBuilds.time("library joins", make)
        lists.withLock { $0.libraryJoins = made }
        return made
    }

    /// CLA-303: the main menu's default covers (`artPool`).
    func artPool(_ make: () -> [Track]) -> [Track] {
        if let kept = lists.withLock({ $0.artPool }) { return kept }
        let made = ListBuilds.time("art pool", make)
        lists.withLock { $0.artPool = made }
        return made
    }

    /// CLA-340 (CTO on #917): the Cover Flow entry that an album ID not in Cover Flow moved to
    /// (`coverFlowAlbumID`), by that ID; nil when none. Now Playing reads it at each render.
    func movedEntry(_ id: String, _ make: () -> String?) -> String? {
        if let kept = lists.withLock({ $0.movedEntries[id] }) { return kept }
        let made = make()
        lists.withLock { $0.movedEntries[id] = .some(made) }
        return made
    }

    /// Smooth moves C1 (Jason's OK 19:38 JST 12-19): `albumCovers` (`large` false) and
    /// `albumLargeCovers`. Cover Flow reads both on each redraw, and each walked all the songs:
    /// with 45-67 covers landing in a door open, that walk ran twice per landing.
    func covers(large: Bool, _ make: () -> [String: String]) -> [String: String] {
        if let kept = lists.withLock({ large ? $0.largeCovers : $0.covers }) { return kept }
        let made = ListBuilds.time(large ? "large covers" : "covers", make)
        lists.withLock { if large { $0.largeCovers = made } else { $0.covers = made } }
        return made
    }

    static func == (a: AlbumListCache, b: AlbumListCache) -> Bool { true }
}
