import Testing
@testable import ClasifyCore

/// #1423 (a tester's report, build 190): "Playlists stuck on this": the loading rows, with the
/// offline mark, with a good network.
@Suite struct PlaylistsStuckTests {
    /// The phone's main menu at 10 with a network that held (or none), nothing read yet.
    func phone(setting: Bool, path: Bool) -> AppState {
        var s = mainMenu()
        s.platform = .phone
        s.words = .appleMusic
        s.service = .appleMusic
        s.library = []; s.loadedTracks = []; s.playlistsLoaded = false; s.toast = ""
        s.offlineSetting = setting
        send(&s, .networkPath(satisfied: path), now: 10)
        beat(&s, from: 10, to: 14)
        return s
    }

    /// The phone's beat: a `.tick` each 250 ms.
    func beat(_ s: inout AppState, from: Double, to: Double) {
        for t in stride(from: from, through: to, by: 0.25) where s.tickDue(at: t) { send(&s, .tick, now: t) }
    }

    /// The Playlists row of the main menu, pressed.
    @discardableResult func openPlaylists(_ s: inout AppState, at t: Double) -> [Effect] {
        s.top.sel = s.rows(for: s.top).firstIndex(of: .playlists) ?? -1
        return send(&s, .select, now: t)
    }

    func reads(_ fx: [Effect]) -> [Int] {
        fx.compactMap { if case .fetchPlaylists(let token) = $0 { token } else { nil } }
    }

    // MARK: A read that never answers

    /// With no network the 10 s limit (`AppState.loadLimit`) ends the look, as built.
    @Test func noNetworkEndsTheLoadingLook() {
        var s = phone(setting: false, path: false)
        #expect(reads(openPlaylists(&s, at: 20)).count == 1)
        beat(&s, from: 20, to: 31)
        #expect(s.top.screen == .playlists && s.top.error && !s.top.loading)
    }

    /// The report: Offline Mode on, Wi-Fi there, and the playlist read never answers. The read's
    /// own limit must end the look ("Can’t reach"), and Center must start a new read. With the
    /// setting off it is the same fault with no mark.
    @MainActor @Test(arguments: [true, false]) func aHungReadEndsTheLookAndCenterReadsAgain(setting: Bool) async {
        let library = HungLibrary()
        var start = phone(setting: setting, path: true)
        start.top.sel = start.rows(for: start.top).firstIndex(of: .playlists) ?? -1
        let store = Store(player: FakePlayer(), library: library, state: start, env: Dependencies(now: { 30 }, random: { _ in 0 }), platform: .phone)
        store.send(.select)
        #expect(await until { library.asked == 1 && library.limits == [.seconds(60)] })
        #expect(store.state.top.screen == .playlists && store.state.top.loading && store.state.isOffline == setting)
        library.passLimit()
        #expect(await until { store.state.top.error }, "the loading look never ends")
        store.send(.select)  // Center: try again
        #expect(await until { library.asked == 2 }, "Center waits for the hung read")
        #expect(await until { store.state.playlistsLoaded && !store.state.top.loading && !store.state.top.error })
        library.end()
    }

    /// MENU, then Playlists again: a new read too, not the hung one.
    @MainActor @Test func aNewOpenDoesNotJoinTheHungRead() async {
        let library = HungLibrary()
        var start = phone(setting: true, path: true)
        start.top.sel = start.rows(for: start.top).firstIndex(of: .playlists) ?? -1
        let store = Store(player: FakePlayer(), library: library, state: start, env: Dependencies(now: { 30 }, random: { _ in 0 }), platform: .phone)
        store.send(.select)
        #expect(await until { library.asked == 1 && !library.limits.isEmpty })
        store.send(.menu)
        library.passLimit()
        #expect(await until { library.running == 0 }, "the hung read is still kept")
        store.send(.select)
        #expect(await until { library.asked == 2 }, "the new open joined the hung read")
        #expect(await until { store.state.playlistsLoaded && !store.state.top.loading })
        library.end()
    }

    /// Up to 10 s for work on other threads (a read's answer is prepared off the main thread).
    @MainActor private func until(_ ok: () -> Bool) async -> Bool {
        for _ in 0..<2000 {
            if ok() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return ok()
    }

    // MARK: The other paths: each must end the look

    @Test func aFailedReadEndsTheLook() {
        var s = phone(setting: true, path: true)
        let token = reads(openPlaylists(&s, at: 20)).first ?? -1
        send(&s, .playlistsLoaded(token: token, playlists: nil), now: 21)
        #expect(s.top.error && !s.top.loading)
    }

    @Test func anAnswerWithNoDownloadedSetEndsTheLook() {
        var s = phone(setting: true, path: true)
        let token = reads(openPlaylists(&s, at: 20)).first ?? -1
        #expect(s.downloaded == nil)
        send(&s, .playlistsLoaded(token: token, playlists: [focusInfo]), now: 21)
        #expect(!s.top.loading && !s.top.error && s.rows(for: s.top).contains(.playlist("focus")))
    }

    /// Opened while the sign-in at launch still checks: its read starts at `.restored`.
    @Test func aListOpenedBeforeTheSignInReadsAfterIt() {
        var s = phone(setting: true, path: true)
        s.signedIn = false; s.restoring = true; s.authAttempt = 5
        #expect(reads(openPlaylists(&s, at: 20)).isEmpty)
        let token = reads(send(&s, .restored(token: 5, ok: true), now: 22)).first ?? -1
        send(&s, .playlistsLoaded(token: token, playlists: [focusInfo]), now: 23)
        #expect(!s.top.loading && !s.top.error)
    }

    /// Duo: an unfold and a fold while the list loads.
    @Test func aFoldKeepsTheRead() {
        var s = phone(setting: true, path: true)
        let token = reads(openPlaylists(&s, at: 20)).first ?? -1
        send(&s, .screenShape(.wide), now: 21)
        beat(&s, from: 21, to: 22)
        send(&s, .screenShape(.tall), now: 22)
        send(&s, .playlistsLoaded(token: token, playlists: [focusInfo]), now: 23)
        #expect(s.top.screen == .playlists && !s.top.loading && !s.top.error)
    }

    /// Duo: the answer comes while the inner display shows.
    @Test func anAnswerOnTheInnerDisplayFillsTheList() {
        var s = phone(setting: true, path: true)
        let token = reads(openPlaylists(&s, at: 20)).first ?? -1
        send(&s, .screenShape(.wide), now: 21)
        send(&s, .playlistsLoaded(token: token, playlists: [focusInfo]), now: 22)
        send(&s, .screenShape(.tall), now: 23)
        #expect(s.top.screen == .playlists && !s.top.loading && !s.top.error)
    }

    /// Another Apple Account: the main menu comes back, and Playlists reads again.
    @Test func anAccountChangeLeavesNoLoadingList() {
        var s = phone(setting: true, path: true)
        s.setupDone = true
        let old = reads(openPlaylists(&s, at: 20)).first ?? -1
        send(&s, .accountChanged, now: 21)
        #expect(s.stack.map(\.screen) == [.main])
        send(&s, .restored(token: s.authAttempt, ok: true), now: 22)
        let token = reads(openPlaylists(&s, at: 23)).first ?? -1
        #expect(token != old)
        send(&s, .playlistsLoaded(token: old, playlists: nil), now: 24)
        send(&s, .playlistsLoaded(token: token, playlists: [focusInfo]), now: 25)
        #expect(!s.top.loading && !s.top.error)
    }
}

/// A library whose first playlist read never answers; the next ones do. It reads as the app does
/// (`AppleMusicReads.libraryPlaylists`): one shared read with a time limit.
@MainActor private final class HungLibrary: Library {
    let words = LibraryWords.appleMusic
    var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)?
    private let list = SharedReads<String, [Playlist]>()
    private var hung: [CheckedContinuation<Void, Never>] = [], waits: [CheckedContinuation<Void, Never>] = []
    private(set) var limits: [Duration] = []
    private(set) var asked = 0, running = 0

    func playlists() async -> [Playlist]? {
        running += 1
        defer { running -= 1 }
        return try? await list.value("") {
            try await TimeLimit.run(TimeLimit.playlistList, sleep: { await self.wait($0) }) { await self.request() }
        }
    }

    /// MusicKit's request.
    private func request() async -> [Playlist] {
        asked += 1
        if asked == 1 { await withCheckedContinuation { hung.append($0) } }
        return [focusInfo]
    }

    /// The limit's wait: it passes only at `passLimit`, so the test needs no real 60 s.
    private func wait(_ limit: Duration) async {
        limits.append(limit)
        await withCheckedContinuation { waits.append($0) }
    }
    /// The read's time limit passes.
    func passLimit() { waits.forEach { $0.resume() }; waits = [] }
    /// The hung request ends, so the test leaves nothing behind.
    func end() { hung.forEach { $0.resume() }; hung = []; passLimit() }

    func rereadPlaylists() async -> [Playlist]? { await playlists() }
    func tracks(of playlist: String) async -> [Track]? { [] }
    func reread(_ playlist: String) async -> [Track]? { [] }
    func track(_ id: String) async -> Track? { nil }
    func artists() async -> [Playlist]? { [] }
    func prefetch() async -> LibraryCount { LibraryCount(playlists: nil, songs: nil) }
    func logIn(page: String?) async -> LoginResult { .ok }
    func cancelLogIn() async {}
    func restoreSession() async -> LoginResult { .ok }
    func logOut() {}
}
