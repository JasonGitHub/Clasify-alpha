import Testing
@testable import ClasifyCore

/// Paid flow (Jason 23:50 JST 12-07): a launch build that is not joined also locks after
/// `freeTimeLimit` seconds of use: only while the window shows, from the end of setup. The pay
/// screen then shows and stays.
@Suite struct FreeTimeTests {
    let launch = BetaBuild(signed: 1000, number: 600, launch: true)
    let spot = WindowSpot(area: 4, mainScreen: true, screens: 1, width: 1512, height: 982)

    func free(_ s: AppState = mainMenu()) -> AppState {
        var s = s
        s.beta = launch
        s.activated = false
        return s
    }

    /// Time counts between window reports while the window shows, not while it is hidden.
    @Test func onlyTheVisibleTimeCounts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyTheVisibleTimeCounts") }

        var s = free()
        send(&s, .window(spot), now: 100)
        send(&s, .window(spot), now: 160)
        #expect(s.freeSeconds == 60)
        send(&s, .window(nil), now: 190)  // hidden at 190
        #expect(s.freeSeconds == 90 && s.freeShownAt == nil)
        send(&s, .window(nil), now: 400)
        send(&s, .window(spot), now: 500)
        #expect(s.freeSeconds == 90)
        send(&s, .willQuit(openSeconds: nil), now: 530)  // a quit keeps the time up to it
        #expect(s.freeSeconds == 120 && s.settings.freeSeconds == 120)
    }

    /// A long gap between two reports (a sleep) counts at most `windowGapLimit`.
    @Test func aLongGapCountsLittle() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLongGapCountsLittle") }

        var s = free()
        send(&s, .window(spot), now: 100)
        send(&s, .window(spot), now: 100 + 3600)
        #expect(s.freeSeconds == windowGapLimit)
    }

    /// No count in setup, in a beta build, or on a joined Mac.
    @Test func setupBetaAndJoinedMacsDoNotCount() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) setupBetaAndJoinedMacsDoNotCount") }

        var setup = free()
        setup.setupDone = false
        send(&setup, .window(spot), .window(spot))
        send(&setup, .window(spot), now: 200)
        #expect(setup.freeSeconds == 0)
        var beta = free()
        beta.beta = BetaBuild(signed: 1000, number: 600)
        send(&beta, .window(spot), now: 100)
        send(&beta, .window(spot), now: 160)
        #expect(beta.freeSeconds == 0)
        var joined = free()
        joined.activated = true
        send(&joined, .window(spot), now: 100)
        send(&joined, .window(spot), now: 160)
        #expect(joined.freeSeconds == 0)
        joined.freeSeconds = freeTimeLimit
        #expect(!joined.payGated && !joined.payLockDue)
    }

    /// The limit passes during a song: the tick locks at once and pauses; the pay screen stays.
    /// "It's yours." plays that song again.
    @Test func theLimitLocksDuringASong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLimitLocksDuringASong") }

        var s = free(playing(0))
        s.freeSeconds = freeTimeLimit - 10
        send(&s, .window(spot), now: 100)
        #expect(!s.tickDue(at: 109) || !s.freeTimeDue(at: 109))
        #expect(s.freeTimeDue(at: 110) && s.tickDue(at: 110))
        let fx = send(&s, .tick, now: 110)
        #expect(s.freeSeconds == freeTimeLimit && s.payGated && s.top.screen == .pay && s.payStep == .join)
        #expect(!s.isPlaying && s.payResume == TrackRef(playlist: "focus", track: "f0"))
        #expect(fx.contains { if case .checkActivation = $0 { true } else { false } })
        send(&s, .menu, now: 111)
        #expect(s.top.screen == .pay)  // it stays
        send(&s, .activation(.active(), request: s.activateRequest), now: 112)
        #expect(s.payStep == .joined && s.activated)
        send(&s, .tick, now: 112 + payJoinedBeat)
        #expect(s.top.screen == .now && s.current?.track == "f0" && s.isPlaying)
    }

    /// A locked Mac that shows another screen (a launch) gets the pay screen at the next tick,
    /// with no song to play after the unlock. Not during setup or a login.
    @Test func aLockedMacGetsThePayScreenAtTheNextTick() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLockedMacGetsThePayScreenAtTheNextTick") }

        var s = free()
        s.freeSeconds = freeTimeLimit
        #expect(s.payLockDue && s.tickDue(at: 100))
        send(&s, .tick)
        #expect(s.top.screen == .pay && s.payResume == nil && !s.payLockDue)
        var setup = free()
        setup.freeSeconds = freeTimeLimit
        setup.setupDone = false
        #expect(!setup.payLockDue)
        var songs = free(playing(0))
        songs.freeSongs = ["f5", "f6", "f0"]  // the third song counted and still plays: it ends first
        #expect(!songs.payLockDue)
        songs.isPlaying = false
        #expect(songs.payLockDue)
    }

    /// CTO on #621: "A new version is out" stays on top of a locked Mac, with no loop, so "Get
    /// New Version" still works; the pay screen shows when the notice closes.
    @Test func theNewVersionNoticeStaysOverTheLock() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNewVersionNoticeStaysOverTheLock") }

        var s = free()
        s.touched = false
        s.freeSeconds = freeTimeLimit
        send(&s, .tick)
        #expect(s.top.screen == .pay)
        send(&s, .latestBeta(601))  // the notice comes over the pay screen
        #expect(s.top.screen == .betaNew)
        send(&s, .tick, .tick)
        #expect(s.top.screen == .betaNew && s.stack.filter { $0.screen == .pay }.count == 1)
        #expect(send(&s, .select).contains(.getNewBeta))
        #expect(s.top.screen == .pay && !s.payLockDue)

        var first = free(playing(0))  // the notice shows first; the time ends under it
        first.stack.append(Frame(screen: .betaNew))
        first.freeSeconds = freeTimeLimit
        send(&first, .tick)
        #expect(first.top.screen == .betaNew && !first.isPlaying && first.stack.dropLast().last?.screen == .pay)
        send(&first, .tick)
        #expect(first.stack.filter { $0.screen == .pay }.count == 1)
        send(&first, .menu)
        #expect(first.top.screen == .pay)
    }

    /// Codex on #621: the Mac joins while the notice covers the pay screen; when the notice
    /// closes, "It's yours." shows and goes as built.
    @Test func aJoinUnderTheNoticeShowsItsYours() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aJoinUnderTheNoticeShowsItsYours") }

        var s = free()
        s.stack.append(Frame(screen: .betaNew))
        s.freeSeconds = freeTimeLimit
        send(&s, .tick, now: 100)
        send(&s, .activation(.active(), request: s.activateRequest), now: 101)
        #expect(s.activated && s.top.screen == .betaNew)
        send(&s, .menu, now: 102)
        #expect(s.top.screen == .pay && s.tickDue(at: 102))
        send(&s, .tick, now: 102)
        #expect(s.payStep == .joined)
        send(&s, .tick, now: 102 + payJoinedBeat)
        #expect(s.top.screen == .main)
    }

    /// Codex on #621: the time ends while Settings > Sign in waits over a song: the song stops
    /// and plays again after "It's yours.".
    @Test func theLimitStopsASongDuringASignIn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLimitStopsASongDuringASignIn") }

        var s = free(playing(0))
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        s.top.sel = s.rows(for: s.top).count - 1
        send(&s, .select, now: 100)
        #expect(s.top.screen == .pay && s.paySignIn && s.isPlaying)
        s.freeSeconds = freeTimeLimit - 5
        send(&s, .window(spot), now: 100)
        #expect(s.tickDue(at: 105))
        send(&s, .tick, now: 105)
        #expect(!s.isPlaying && s.payResume == TrackRef(playlist: "focus", track: "f0") && s.payStep == .waiting)
        send(&s, .activation(.active(), request: s.activateRequest), now: 106)
        send(&s, .tick, now: 106 + payJoinedBeat)
        #expect(s.top.screen == .now && s.current?.track == "f0" && s.isPlaying)
    }

    /// Sign in from Settings before the lock works as built; if the lock comes during its wait,
    /// Cancel goes back to "Join myPod" and the pay screen stays.
    @Test func aSignInWaitThatMeetsTheLockStays() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSignInWaitThatMeetsTheLockStays") }

        var s = free()
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        s.top.sel = s.rows(for: s.top).count - 1
        send(&s, .select)
        #expect(s.top.screen == .pay && s.paySignIn && s.payStep == .waiting)
        s.freeSeconds = freeTimeLimit
        send(&s, .menu)
        #expect(s.top.screen == .pay && s.payStep == .join && !s.paySignIn)
    }

    /// `free.seconds` is saved; a bad value reads as 0, a large one as the limit.
    @Test func theTimeIsSaved() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTimeIsSaved") }

        let store = FakeSettings()
        var saved = Settings()
        saved.freeSeconds = 125.5
        saved.save(to: store)
        #expect(store.values["free.seconds"] == "125.5" && Settings(from: store).freeSeconds == 125.5)
        saved.freeSeconds = 0
        saved.save(to: store)
        #expect(store.values["free.seconds"] == nil)
        for (text, read) in [("nan", 0.0), ("-5", 0), ("99999", freeTimeLimit), ("x", 0)] {
            store.values["free.seconds"] = text
            #expect(Settings(from: store).freeSeconds == read)
        }
    }
}
