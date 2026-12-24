import Testing
@testable import ClasifyCore

/// CLA-269 (Jason 22:50 JST 12-13): when the iPhone's Apple account changes while the app runs,
/// the music stops, the old lists and queue go, and the new account's library reads as after
/// a sign in, under the main menu. The Mac does nothing.
@Suite struct AccountChangedTests {
    /// Playing Focus on Apple Music, on `platform`.
    func playingAppleMusic(on platform: Platform) -> AppState {
        var s = playing(2)
        s.platform = platform
        s.service = .appleMusic
        return s
    }

    @Test func onlyThePhoneWatchesTheAccount() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneWatchesTheAccount") }

        #expect(Features(.phone).accountWatch)
        #expect(!Features(.mac).accountWatch && !Features(.macStore).accountWatch)
    }

    @Test func onThePhoneTheMusicStopsTheListsGoAndTheNewAccountReads() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onThePhoneTheMusicStopsTheListsGoAndTheNewAccountReads") }

        var s = playingAppleMusic(on: .phone)
        let attempt = s.authAttempt
        let fx = send(&s, .accountChanged)
        #expect(fx == [.stop, .logOut, .setService(.appleMusic), .restoreSession(token: attempt + 1, ask: false)])  // setService: old reads are dropped
        #expect(s.current == nil && !s.isPlaying)
        #expect(s.library.isEmpty && !s.playlistsLoaded && s.loadedTracks.isEmpty)
        #expect(!s.signedIn && s.restoring && s.stack.map(\.screen) == [.main])
        // The restore answers: signed in again, and the new library reads.
        #expect(send(&s, .restored(token: attempt + 1, ok: true)).contains(.prefetch))
        #expect(s.signedIn && !s.restoring && s.top.screen == .main)
    }

    /// #1289: on the phone a failed restore is an account never asked for access: the first-run
    /// Hello plays again (the Mac keeps the login screen, `NeverAskedHelloTests`).
    @Test func aFailedRestoreShowsTheFirstRunHello() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedRestoreShowsTheFirstRunHello") }

        var s = playingAppleMusic(on: .phone)
        send(&s, .accountChanged)
        send(&s, .restored(token: s.authAttempt, ok: false))
        #expect(!s.signedIn && s.stack.map(\.screen) == [.hello] && !s.setupDone)
    }

    @Test func theMacDoesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacDoesNothing") }

        for platform in [Platform.mac, .macStore] {
            var s = playingAppleMusic(on: platform)
            let before = s
            #expect(send(&s, .accountChanged).isEmpty)
            #expect(s == before)
        }
    }

    @Test func nothingHappensWhenNotSignedInOrDuringARestore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nothingHappensWhenNotSignedInOrDuringARestore") }

        var s = AppState(platform: .phone)
        s.service = .appleMusic
        #expect(send(&s, .accountChanged).isEmpty && !s.restoring)
        var r = playingAppleMusic(on: .phone)
        send(&r, .accountChanged)
        let token = r.authAttempt
        #expect(send(&r, .accountChanged).isEmpty && r.authAttempt == token)  // the first restore still runs
    }

    /// The play log says what the app did with the change.
    @MainActor @Test func thePlayLogSaysWhatWasDone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlayLogSaysWhatWasDone") }

        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: playingAppleMusic(on: .phone),
                          env: Dependencies(now: { 0 }, random: { _ in 0 }), platform: .phone)
        let log = PlayLog()
        log.start()
        store.playLog = log
        store.send(.accountChanged)
        store.send(.accountChanged)  // the restore still runs
        #expect(log.text.contains("account changed: lists and queue forgotten, reading again"))
        #expect(log.text.contains("account changed: nothing done"))
    }

    /// Only the music, the lists and the reads go: no event (`.track`), the settings stay, and
    /// the myPod sign in and the phone's lock card setting stay.
    @Test func noEventAndTheSettingsStay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noEventAndTheSettingsStay") }

        var s = playingAppleMusic(on: .phone)
        s.settings.shuffle = !s.settings.shuffle
        let before = s
        let fx = reduceDeep(&s, .accountChanged, Dependencies(now: { 100 }, random: { _ in 0 }))
        #expect(!fx.contains { !$0.isNotTrack })
        #expect(s.settings == before.settings && s.activated == before.activated)
    }

    /// CLA-253: a new account with no subscription gets in with its own songs, with no prompt
    /// (the restore never asks) and no Not subscribed screen.
    @MainActor @Test func aNewAccountWithNoSubscriptionGetsIn() async {
        let lib = FakeLibrary()
        lib.loginResult = .notPremium
        let store = Store(player: FakePlayer(), library: lib, state: playingAppleMusic(on: .phone),
                          env: Dependencies(now: { 0 }, random: { _ in 0 }), platform: .phone)
        store.send(.accountChanged)
        for _ in 0..<1000 where store.state.restoring { await Task.yield() }
        #expect(lib.restoreAsks == [false])
        #expect(store.state.signedIn && store.state.top.screen == .main && !store.state.catalogPlays)
    }

    /// CTO on #779: the `.setService` of the same service on the phone resets nothing else: the
    /// settings and the library words stay, and only the main menu covers of the old account go
    /// (as at any sign out). The lock card ends because nothing plays.
    @MainActor @Test func theSameServiceAgainResetsNothingElse() async {
        let lib = FakeLibrary()
        let start = playingAppleMusic(on: .phone)
        let store = Store(player: FakePlayer(), library: lib, state: start,
                          env: Dependencies(now: { 0 }, random: { _ in 0 }), platform: .phone)
        var set: [MusicService] = []
        store.onSetService = { set.append($0) }  // the phone sets none; this only counts the calls
        store.send(.accountChanged)
        for _ in 0..<1000 where store.state.restoring { await Task.yield() }
        #expect(set == [.appleMusic])
        #expect(store.state.service == .appleMusic && store.state.words == start.words)
        #expect(store.state.settings == start.settings)
        #expect(store.state.current == nil)
    }
}
