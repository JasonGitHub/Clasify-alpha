import Testing
@testable import ClasifyCore

/// #1423, the other lists (Jason 04:23 JST 12-27, "Yes, all of them"): a playlist's songs,
/// Favorite Songs and Artists end their loading look after 60 seconds with no answer, as
/// Playlists does (`PlaylistsStuckTests`), and Center or a new open starts a new read.
@Suite struct ListsStuckTests {
    /// The list to open.
    enum Case: CaseIterable { case playlist, favorites, artists }

    @MainActor private func open(_ which: Case, _ library: HungLists) -> Store {
        var s = PlaylistsStuckTests().phone(setting: false, path: true)
        if which != .artists {
            let token = PlaylistsStuckTests().reads(PlaylistsStuckTests().openPlaylists(&s, at: 20)).first ?? -1
            send(&s, .playlistsLoaded(token: token, playlists: [focusInfo]), now: 21)
        }
        let row: Row = switch which { case .playlist: .playlist("focus"); case .favorites: .playlist(Playlist.likedSongsID); case .artists: .artists }
        s.top.sel = s.rows(for: s.top).firstIndex(of: row) ?? -1
        #expect(s.top.sel >= 0, "no \(row) row")
        let store = Store(player: FakePlayer(), library: library, state: s, env: Dependencies(now: { 30 }, random: { _ in 0 }), platform: .phone)
        store.send(.select)
        return store
    }

    @MainActor private func key(_ which: Case) -> String {
        switch which { case .playlist: "focus"; case .favorites: Playlist.likedSongsID; case .artists: AppState.artistsKey }
    }

    @MainActor @Test(arguments: Case.allCases) func aHungReadEndsTheLookAndCenterReadsAgain(_ which: Case) async {
        let key = key(which), library = HungLists(hangs: key)
        let store = open(which, library)
        #expect(await until { library.asked[key] == 1 })
        #expect(store.state.top.loading && !store.state.top.error)
        library.passLimit()
        #expect(await until { store.state.top.error && !store.state.top.loading }, "the loading look never ends")
        store.send(.select)  // Center: try again
        #expect(await until { library.asked[key] == 2 }, "Center waits for the hung read")
        #expect(await until { !store.state.top.loading && !store.state.top.error })
        #expect(library.limits.allSatisfy { $0 == .seconds(60) } && !library.limits.isEmpty)
        library.end()
    }

    @MainActor @Test(arguments: Case.allCases) func aNewOpenDoesNotJoinTheHungRead(_ which: Case) async {
        let key = key(which), library = HungLists(hangs: key)
        let store = open(which, library)
        #expect(await until { library.asked[key] == 1 })
        store.send(.menu)
        library.passLimit()
        #expect(await until { library.running == 0 }, "the hung read is still kept")
        store.send(.select)
        #expect(await until { library.asked[key] == 2 }, "the new open joined the hung read")
        #expect(await until { !store.state.top.loading && !store.state.top.error })
        library.end()
    }

    /// Songs with the Library setting All: one playlist that never answers is left out at the
    /// limit, as a playlist that can't be read is, and the rest shows.
    @MainActor @Test func oneHungPlaylistDoesNotHoldTheAllList() async {
        let library = HungLists(hangs: "focus")
        var all: [Track]?, ended = false
        let read = Task { @MainActor in
            all = await library.tracks(of: Playlist.allSongsID)
            ended = true
        }
        #expect(await until { library.asked["focus"] == 1 && library.asked["other"] == 1 })
        library.passLimit()
        #expect(await until { ended }, "one hung playlist holds the All list")
        #expect(all?.map(\.id) == ["other 1"])
        library.end()
        await read.value
        #expect(await library.tracks(of: Playlist.allSongsID)?.count == 2, "the next read has the playlist again")
    }

    /// Up to 10 s for work on other threads.
    @MainActor private func until(_ ok: () -> Bool) async -> Bool {
        for _ in 0..<2000 {
            if ok() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return ok()
    }
}

/// A library whose first read of one list never answers; the next ones do. It reads as the app
/// does (`AppleMusicReads`): shared reads for the songs, and one read each time for the artists.
@MainActor private final class HungLists: Library {
    let words = LibraryWords.appleMusic
    var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)?
    private let hangs: String
    private let songs = SharedReads<String, [Track]>()
    private var hung: [CheckedContinuation<Void, Never>] = [], waits: [CheckedContinuation<Void, Never>] = []
    private(set) var limits: [Duration] = []
    private(set) var asked: [String: Int] = [:], running = 0

    init(hangs: String) { self.hangs = hangs }

    func tracks(of playlist: String) async -> [Track]? {
        running += 1
        defer { running -= 1 }
        guard playlist == Playlist.allSongsID else { return try? await shared(playlist) }
        // As `AppleMusicLibrary.readAllSongs`: a playlist that can't be read is left out.
        async let focus = try? shared("focus"), other = try? shared("other")
        return MergedSongs.allSongs(library: [], playlists: [await focus, await other]).tracks
    }

    private func shared(_ id: String) async throws -> [Track] {
        try await songs.value(id) {
            try await TimeLimit.run(TimeLimit.playlistSongs, sleep: { await self.wait($0) }) {
                await self.request(id)
                return [Track(id: "\(id) 1", title: id, artist: "A", duration: 60)]
            }
        }
    }

    func artists() async -> [Playlist]? {
        running += 1
        defer { running -= 1 }
        return try? await TimeLimit.run(TimeLimit.artistList, sleep: { await self.wait($0) }) {
            await self.request(AppState.artistsKey)
            return [Playlist(id: "a1", name: "A", tracks: [])]
        }
    }

    /// MusicKit's request.
    private func request(_ key: String) async {
        asked[key, default: 0] += 1
        if key == hangs && asked[key] == 1 { await withCheckedContinuation { hung.append($0) } }
    }

    /// The limit's wait: it passes only at `passLimit`, so the test needs no real 60 s.
    private func wait(_ limit: Duration) async {
        limits.append(limit)
        await withCheckedContinuation { waits.append($0) }
    }
    /// The time limits of the reads that run pass.
    func passLimit() { waits.forEach { $0.resume() }; waits = [] }
    /// The hung request ends, so the test leaves nothing behind.
    func end() { hung.forEach { $0.resume() }; hung = []; passLimit() }

    func playlists() async -> [Playlist]? { [focusInfo] }
    func rereadPlaylists() async -> [Playlist]? { [focusInfo] }
    func reread(_ playlist: String) async -> [Track]? { await tracks(of: playlist) }
    func track(_ id: String) async -> Track? { nil }
    func prefetch() async -> LibraryCount { LibraryCount(playlists: nil, songs: nil) }
    func logIn(page: String?) async -> LoginResult { .ok }
    func cancelLogIn() async {}
    func restoreSession() async -> LoginResult { .ok }
    func logOut() {}
}
