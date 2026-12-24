import Testing
@testable import ClasifyCore

/// Jason's OK 01:56 JST 12-14: on the iPhone, while a song plays, 10 s with no input open Now
/// Playing over the screen that shows; MENU goes back to the same screen and row.
@Suite struct IdleNowTests {
    /// Focus track 2 plays; MENU went back to the Focus list at `at`, row 2 selected.
    func phoneOnList(at: Double = 100) -> AppState {
        var s = playing(2)
        s.platform = .phone
        send(&s, .menu, now: at)
        return s
    }

    @Test func onlyThePhoneHasTheJump() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasTheJump") }

        #expect(Features(.phone).idleToNowPlaying)
        #expect(!Features(.mac).idleToNowPlaying && !Features(.macStore).idleToNowPlaying)
    }

    @Test func tenSecondsWithNoInputOpenNowPlayingAndMenuGoesBackToTheSameRow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tenSecondsWithNoInputOpenNowPlayingAndMenuGoesBackToTheSameRow") }

        var s = phoneOnList()
        let list = s.top
        #expect(list.screen == .tracks(playlist: "focus") && list.sel == 2)
        #expect(!s.idleNowDue(at: 109.9) && s.idleNowDue(at: 110))
        send(&s, .tick, now: 109.9)
        #expect(s.top.screen == .tracks(playlist: "focus") && !s.tickDue(at: 109.95))  // the other timers ended
        #expect(s.tickDue(at: 110))  // so the phone's loop sends the tick
        send(&s, .tick, now: 110)
        #expect(s.top.screen == .now && s.stack.count == 4 && s.stack[2] == list)
        #expect(s.navForward && s.navMove == .push)
        send(&s, .menu, now: 111)
        #expect(s.top == list)
        send(&s, .tick, now: 120.9)  // MENU was input: a new full wait
        #expect(s.top == list)
    }

    @Test func pausedMeansNoJump() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) pausedMeansNoJump") }

        var s = phoneOnList()
        s.isPlaying = false
        #expect(!s.idleNowDue(at: 200))
        send(&s, .tick, now: 200)
        #expect(s.top.screen == .tracks(playlist: "focus"))
    }

    @Test func inputRestartsTheTime() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) inputRestartsTheTime") }

        var s = phoneOnList()
        send(&s, .wheel(1), now: 105)
        #expect(!s.idleNowDue(at: 114) && s.idleNowDue(at: 115))
        send(&s, .transport(.playPause), .transport(.playPause), now: 114)  // the lock card keys are input
        #expect(!s.idleNowDue(at: 123) && s.idleNowDue(at: 124))
    }

    @Test func engineReportsAndSideButtonsAreNotInput() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) engineReportsAndSideButtonsAreNotInput") }

        var s = phoneOnList()
        send(&s, .volumeReported(40), .position(5, generation: s.playGen), .trackChanged("f3", playing: true, generation: s.playGen), now: 105)
        #expect(s.lastInputAt == 100 && s.idleNowDue(at: 110))
        #expect(!Action.tick.isUserInput && !Action.volumeReported(1).isUserInput && Action.transport(.next).isUserInput)
        #expect(Action.holdHome.isUserInput)  // CLA-278: hold MENU
        #expect(!Action.audioBadge(nil, track: "t").isUserInput)  // CLA-272: an engine report, not input
    }

    @Test func neverFromNowPlayingSetupSignInOrMessages() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) neverFromNowPlayingSetupSignInOrMessages") }

        var s = playing(2)
        s.platform = .phone
        #expect(!s.idleNowDue(at: 1000))  // Now Playing itself
        for screen: Screen in [.hello, .yourMusic, .loggedIn, .loginFailed, .accessOff, .noSongs, .pickMusic, .login, .auth, .confirm, .pay] {
            var t = s
            t.stack = [Frame(screen: .main), Frame(screen: screen)]
            #expect(!t.idleNowDue(at: 1000), "\(screen)")
            t.stack = [Frame(screen: screen)]
            #expect(!t.idleNowDue(at: 1000), "\(screen)")
        }
        var waits = s  // Codex on #798: a start that waits for its read
        waits.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        #expect(waits.idleNowDue(at: 1000))
        waits.startOnCovers = true
        #expect(!waits.idleNowDue(at: 1000))
        send(&waits, .wheel(1), now: 1000)  // any input ends the wait
        #expect(!waits.startOnCovers)
        waits.coverFlowHoldAt = 995
        #expect(!waits.idleNowDue(at: 1011))
        send(&waits, .tick, now: 995 + AppState.coverFlowHoldLimit)  // the wait's own limit ends it
        #expect(waits.coverFlowHoldAt == nil)
        var loading = s
        loading.stack = [Frame(screen: .main), Frame(screen: .playlists, loading: true, token: 9)]
        #expect(!loading.idleNowDue(at: 1000))
    }

    @Test func fromEveryScreenUnderTheMainMenu() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) fromEveryScreenUnderTheMainMenu") }

        var s = playing(2)
        s.platform = .phone
        for screen: Screen in [.main, .playlists, .albums, .tracks(playlist: "focus"), .settings, .about, .licenses, .license(0), .artists, .coverFlow, .albumPanel(album: "x")] {
            var t = s
            t.stack = screen == .main ? [Frame(screen: .main)] : [Frame(screen: .main), Frame(screen: screen)]
            #expect(t.idleNowDue(at: 1000), "\(screen)")
        }
    }

    @Test func theMacNeverJumps() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacNeverJumps") }

        var s = playing(2)
        send(&s, .menu, now: 100)
        #expect(!s.idleNowDue(at: 1000))
        send(&s, .tick, now: 1000)
        #expect(s.top.screen == .tracks(playlist: "focus"))
    }

    /// The playing album in view in the song panel: the built cover fly (card AH), and MENU flies
    /// back. Another album in view: a plain push.
    @Test func fromThePanelTheBuiltFlyOnlyForThePlayingAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) fromThePanelTheBuiltFlyOnlyForThePlayingAlbum") }

        var s = CoverTapTests().nowPlayingC3()
        s.platform = .phone
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow), Frame(screen: .albumPanel(album: CoverTapTests.clouds))]
        s.stack[1].sel = 5; s.stack[2].sel = 2
        s.lastInputAt = 150
        send(&s, .tick, now: 160)
        #expect(s.top.screen == .now && s.nowOverPanel && s.navMove == .fly)
        send(&s, .menu, now: 161)
        #expect(s.top.screen == .albumPanel(album: CoverTapTests.clouds) && s.navMove == .fly)

        var other = CoverTapTests().nowPlayingC3()
        other.platform = .phone
        other.stack = [Frame(screen: .main), Frame(screen: .coverFlow), Frame(screen: .albumPanel(album: "spotify:album:1"))]
        other.stack[1].sel = 1
        other.lastInputAt = 150
        send(&other, .tick, now: 160)
        #expect(other.top.screen == .now && !other.nowOverPanel && other.navMove == .push)
    }

    @MainActor @Test func thePlayLogSaysWhereFrom() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlayLogSaysWhereFrom") }

        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: phoneOnList(), env: Dependencies(now: { 200 }, random: { _ in 0 }),
                          platform: .phone)
        let log = PlayLog()
        log.start()
        store.playLog = log
        store.send(.tick)
        #expect(log.text.contains("idle: Now Playing from songs"))
    }
}
