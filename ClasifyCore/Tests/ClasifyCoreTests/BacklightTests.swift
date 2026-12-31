import Testing
@testable import ClasifyCore

/// CLA-226 (Jason 21:31 JST 12-14): the dark state. CLA-455: hold does it now, in place of the Keep Screen On setting. With hold on, 20 s
/// with no touch make the myPod screen dark. CLA-461: only a touch on the hold switch lights it.
/// Leaving the app lights it at once. The Mac never goes dark.
@Suite struct BacklightTests {
    /// Focus track 2 plays on the phone; MENU went back to the Focus list at `at`. Hold on.
    func phoneOn(at: Double = 100) -> AppState {
        var s = playing(2)
        s.platform = .phone
        send(&s, .menu, now: at)
        send(&s, .setHold(true), now: at)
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
        off.hold = false
        send(&off, .tick, now: 500)
        #expect(!off.backlightDark && !off.darkDue(at: 500))
        var mac = playing(2)
        mac.hold = true  // no switch on the Mac; even so
        send(&mac, .tick, now: 500)
        #expect(!mac.backlightDark)
        // A lit screen stopped for 2 minutes does not go dark (as before CLA-317).
        var lit = phoneOn()
        lit.isPlaying = false
        send(&lit, .tick, now: 101)  // the stop clock starts
        send(&lit, .touchDown, now: 230)  // a touch: the screen was not left 20 s quiet before the 2 minutes
        #expect(!lit.keepAwake(at: 300) && !lit.darkDue(at: 300))
        send(&lit, .tick, now: 300)
        #expect(!lit.backlightDark)
    }

    /// CLA-317 (Jason 01:26 JST 12-15, "stay dark and give it back to ios to lock"): stopped for
    /// 2 minutes, auto-lock is on again but the dark screen stays dark, so the phone locks from
    /// dark. A touch lights it as always.
    @Test func afterTwoMinutesStoppedTheDarkScreenStaysDarkAndThePhoneMayLock() {
        var s = phoneOn()
        send(&s, .tick, now: 120)
        #expect(s.backlightDark)
        s.isPlaying = false
        send(&s, .tick, now: 130)
        #expect(s.playStoppedAt == 130 && s.keepAwake(at: 249.9) && !s.keepAwake(at: 250))
        #expect(!s.litDue(at: 250) && !s.litDue(at: 10_000))
        send(&s, .tick, now: 250)
        send(&s, .tick, now: 10_000)  // Auto-Lock "Never": dark until a touch
        #expect(s.backlightDark && !s.keepAwake(at: 10_000))
        send(&s, .wake, now: 10_001)
        #expect(!s.backlightDark && !s.keepAwake(at: 10_001) && !s.darkDue(at: 20_000))
    }

    /// CLA-317: the music plays again while dark past the 2 minutes (the lock card, headphones):
    /// the screen stays dark and the phone stays awake again.
    @Test func playingAgainWhileDarkStaysDarkAndAwake() {
        var s = phoneOn()
        send(&s, .tick, now: 120)
        s.isPlaying = false
        send(&s, .tick, now: 130)
        send(&s, .tick, now: 300)
        #expect(s.backlightDark && !s.keepAwake(at: 300))
        s.isPlaying = true
        send(&s, .tick, now: 301)
        #expect(s.playStoppedAt == nil && s.keepAwake(at: 301) && s.backlightDark && !s.litDue(at: 301))
    }

    /// CLA-317: hold off, or leaving the app, still lights the dark screen past the 2 minutes.
    @Test func theSettingOffStillLightsTheDarkScreen() {
        var s = phoneOn()
        send(&s, .tick, now: 120)
        s.isPlaying = false
        send(&s, .tick, now: 130)
        send(&s, .tick, now: 300)
        #expect(s.backlightDark)
        s.hold = false
        #expect(s.litDue(at: 301))
        var away = s
        away.hold = true
        send(&away, .appInactive, now: 302)
        #expect(!away.backlightDark)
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

    /// CLA-461 (Jason "build" 22:11 JST 12-31): in the dark a touch on the wheel, the center or the
    /// screen does nothing: no light, no count (the padlock's blink), and no clock starts again.
    @Test func anInputInTheDarkDoesNothing() {
        for input in [Action.select, .menu, .wheel(1), .play, .next, .prev, .holdHome, .holdCenter, .nowCoverTap, .toggleShuffle,
                      .flowTap(index: 0), .wheelFollow(turned: 30), .lockedTouch] {
            var s = phoneOn()
            send(&s, .tick, now: 110)
            send(&s, .tick, now: 120)
            let dark = s
            #expect(dark.backlightDark)
            #expect(send(&s, input, now: 125).isEmpty, "\(input)")
            #expect(s == dark, "\(input)")
        }
    }

    /// The lock card, the headphones and the volume work in the dark, and it stays dark.
    @Test func theLockCardWorksInTheDark() {
        var s = phoneOn()
        send(&s, .tick, now: 120)
        send(&s, .transport(.playPause), now: 125)
        #expect(s.backlightDark && !s.isPlaying)
    }

    /// No dark screen with hold off: hold goes off only with a light.
    @Test func thereIsNoDarkWithHoldOff() {
        var s = phoneOn()
        send(&s, .tick, now: 120)
        #expect(s.backlightDark)
        var reset = s
        send(&reset, .reset, now: 121)
        #expect(!reset.backlightDark || reset.hold)
        send(&s, .setHold(false), now: 125)
        #expect(!s.backlightDark && !s.hold && s.lastTouchAt == 125)
        for at in [145.0, 500, 5_000] {
            send(&s, .tick, now: at)
            #expect(!s.backlightDark)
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
        off.hold = false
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

    @Test func withHoldOffThereIsNoDarkClock() {
        var off = mainMenu()
        off.platform = .phone
        send(&off, .launch, now: 1_000)
        send(&off, .select, now: 1_001)
        #expect(off.lastTouchAt == 0)  // Off: no dark clock, the state is as before
        #expect(!Action.wake.isUserInput && !Action.appInactive.isUserInput && !Action.appActive.isUserInput)
    }
}
