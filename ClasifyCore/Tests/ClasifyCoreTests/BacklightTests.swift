import Testing
@testable import ClasifyCore

/// CLA-226 (Jason 21:31 JST 12-14): Keep Screen On, the dark state. With the setting On, 20 s
/// with no touch make the myPod screen dark; the first touch only lights it. Leaving the app
/// lights it at once. The Mac never goes dark.
@Suite struct BacklightTests {
    /// Focus track 2 plays on the phone; MENU went back to the Focus list at `at`. Keep Screen On.
    func phoneOn(at: Double = 100) -> AppState {
        var s = playing(2)
        s.platform = .phone
        s.keepScreenOn = true
        send(&s, .menu, now: at)
        return s
    }

    @Test func twentySecondsWithNoTouchMakeTheScreenDarkAfterNowPlayingAtTen() {
        var s = phoneOn()
        #expect(s.lastTouchAt == 100 && !s.darkDue(at: 119.9) && s.darkDue(at: 120))
        send(&s, .tick, now: 110)  // 10 s: Now Playing opens, as built
        #expect(s.top.screen == .now && !s.backlightDark)
        #expect(s.lastInputAt == 110 && s.lastTouchAt == 100)  // the jump does not move the dark clock
        #expect(s.tickDue(at: 120))  // so the phone's loop sends the tick
        send(&s, .tick, now: 120)
        #expect(s.backlightDark && s.top.screen == .now)
        #expect(AppState.darkAfter == 20)
    }

    @Test func offTheMacAndAStopOfTwoMinutesNeverGoDark() {
        var off = phoneOn()
        off.keepScreenOn = false
        send(&off, .tick, now: 500)
        #expect(!off.backlightDark && !off.darkDue(at: 500))
        var mac = playing(2)
        mac.keepScreenOn = true  // no row on the Mac; even so
        send(&mac, .tick, now: 500)
        #expect(!mac.backlightDark)
        // Stopped for 2 minutes: the phone may lock as normal, so the dark screen lights.
        var s = phoneOn()
        send(&s, .tick, now: 120)
        #expect(s.backlightDark)
        s.isPlaying = false
        send(&s, .tick, now: 130)
        #expect(s.playStoppedAt == 130 && s.backlightDark)
        #expect(!s.litDue(at: 249.9) && s.litDue(at: 250) && s.tickDue(at: 250))
        send(&s, .tick, now: 250)
        #expect(!s.backlightDark && !s.darkDue(at: 300))
    }

    @Test func theWakeOnlyLightsAndStartsBothClocksAgain() {
        var s = phoneOn()
        send(&s, .tick, now: 120)
        let dark = s
        #expect(dark.backlightDark)
        #expect(send(&s, .wake, now: 125).isEmpty)
        #expect(!s.backlightDark && s.stack == dark.stack && s.top == dark.top)
        #expect(s.lastTouchAt == 125 && s.lastInputAt == 125)
        #expect(!s.darkDue(at: 144.9) && s.darkDue(at: 145))
    }

    @Test func anInputOnTheDarkScreenIsTakenAsTheWake() {
        for input in [Action.select, .menu, .wheel(1), .play, .next, .prev, .holdHome, .holdCenter, .nowCoverTap] {
            var s = phoneOn()
            send(&s, .tick, now: 110)
            send(&s, .tick, now: 120)
            let dark = s
            #expect(send(&s, input, now: 125).isEmpty, "\(input)")
            #expect(!s.backlightDark && s.stack == dark.stack && s.top == dark.top && s.nowMode == dark.nowMode, "\(input)")
            #expect(s.isPlaying == dark.isPlaying && s.current == dark.current && s.t == dark.t, "\(input)")
            #expect(s.lastTouchAt == 125, "\(input)")
        }
    }

    @Test func aTouchAnywhereOnTheLitScreenStartsTheTwentySecondsAgain() {
        var s = phoneOn()
        let before = s
        #expect(send(&s, .touchDown, now: 115).isEmpty)
        var expected = before
        expected.lastTouchAt = 115
        #expect(s == expected)  // only the dark clock moves: no screen change, no Now Playing clock
        #expect(!s.darkDue(at: 134.9) && s.darkDue(at: 135))
        #expect(!Action.touchDown.isUserInput)
        var off = phoneOn()
        off.keepScreenOn = false
        let offBefore = off
        send(&off, .touchDown, now: 115)
        #expect(off == offBefore)  // Off: nothing changes
    }

    @Test func leavingTheAppLightsAtOnceAndComingBackStartsTheTwentySeconds() {
        var s = phoneOn()
        send(&s, .tick, now: 120)
        #expect(s.backlightDark)
        #expect(send(&s, .appInactive, now: 121).isEmpty)
        #expect(!s.backlightDark && !s.appFront && !s.darkDue(at: 500))
        #expect(!s.keepAwake(at: 121))  // away: auto-lock is on again (Codex on #860)
        send(&s, .tick, now: 500)
        #expect(!s.backlightDark)  // not while away
        #expect(send(&s, .appActive, now: 600).isEmpty)
        #expect(s.appFront && s.keepAwake(at: 600) && s.lastTouchAt == 600 && !s.darkDue(at: 619.9) && s.darkDue(at: 620))
        send(&s, .tick, now: 620)
        #expect(s.backlightDark)
    }

    @Test func aLaunchStartsTheDarkClock() {
        var s = mainMenu()
        s.platform = .phone
        s.keepScreenOn = true  // the saved setting is read before the launch
        send(&s, .launch, now: 1_000)
        #expect(s.lastTouchAt == 1_000)
        var off = mainMenu()
        off.platform = .phone
        send(&off, .launch, now: 1_000)
        send(&off, .select, now: 1_001)
        #expect(off.lastTouchAt == 0)  // Off: no dark clock, the state is as before
        #expect(!Action.wake.isUserInput && !Action.appInactive.isUserInput && !Action.appActive.isUserInput)
    }
}
