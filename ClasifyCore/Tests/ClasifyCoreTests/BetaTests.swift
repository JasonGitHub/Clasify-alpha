import Testing
@testable import ClasifyCore

/// Card BI v2 (CLA-96): a beta warns once on day 27 and ends on day 30. Ad-hoc builds never end.
@Suite struct BetaTests {
    let beta = BetaBuild(signed: 1000)
    var day27: Double { beta.warnsAt + 1 }
    var day30: Double { beta.endsAt + 1 }

    @Test func aBetaWarnsOnDay27AndEndsOnDay30() {
        #expect(beta.warnsAt == 1000 + 27 * 86_400)
        #expect(beta.endsAt == 1000 + 30 * 86_400)
    }

    /// Change 233: one warning over the main screens, shown once. "Get New Beta" opens the
    /// page and closes it.
    @Test func theWarningShowsOnceAndGetNewBetaClosesIt() {
        var s = mainMenu()
        send(&s, .betaBuild(beta))
        #expect(s.top.screen == .main && s.betaDue == beta.warnsAt)
        send(&s, .tick, now: beta.warnsAt - 1)
        #expect(s.top.screen == .main)
        #expect(send(&s, .tick, now: day27) == [.showWindow])  // card AN.1, 348: a hidden myPod shows
        #expect(s.top.screen == .betaSoon && s.stack.count == 2)
        #expect(s.rows(for: s.top) == [.getNewBeta, .later])
        #expect(s.betaWarned == beta.signed && s.betaDue == beta.endsAt)
        #expect(send(&s, .select, now: day27).contains(.getNewBeta))
        #expect(s.top.screen == .main)
        send(&s, .tick, now: day27 + 60)  // shown once
        #expect(s.top.screen == .main)
    }

    /// Change 233: "Later" and MENU close the warning.
    @Test func laterAndMenuCloseTheWarning() {
        for close in [[Action.wheel(1), .select], [.menu]] {
            var s = mainMenu()
            send(&s, .betaBuild(beta), now: day27)
            #expect(s.top.screen == .betaSoon)
            var fx: [Effect] = []
            for action in close { fx += send(&s, action, now: day27) }
            #expect(!fx.contains(.getNewBeta) && s.top.screen == .main)
        }
    }

    /// The warning waits for the main screens: not during setup or at the login.
    @Test func theWarningWaitsForTheMainScreens() {
        var s = afterSetup()
        send(&s, .betaBuild(beta), .tick, now: day27)
        #expect(s.top.screen == .login && s.betaWarned == nil && s.betaDue == beta.endsAt)
        send(&s, .select, .authDone(token: 1, ok: true), .select, now: day27)
        #expect(s.top.screen == .main && s.betaDue == beta.warnsAt)
        send(&s, .tick, now: day27)
        #expect(s.top.screen == .betaSoon)
    }

    /// No first-time hint draws over the warning: the MENU hint waits for a list.
    @Test func noHintShowsOverTheWarning() {
        var s = mainMenu()
        s.hintsDone.remove(.menu)
        send(&s, .betaBuild(beta), now: day27)
        #expect(s.top.screen == .betaSoon && s.hint == nil)
        send(&s, .wheel(1), now: day27)
        #expect(s.hint == nil)
    }

    /// The warning waits while a list loads: the load ends only on its own frame.
    @Test func theWarningWaitsForALoad() {
        var s = mainMenu()
        send(&s, .wheel(1), .select, now: day27)  // Playlists opens and loads
        #expect(s.top.loading)
        send(&s, .betaBuild(beta), .tick, now: day27)
        #expect(s.top.loading && s.top.screen != .betaSoon && s.betaDue == beta.endsAt)
        s.top.loading = false
        #expect(s.betaDue == beta.warnsAt)
        send(&s, .tick, now: day27)
        #expect(s.top.screen == .betaSoon)
    }

    /// A new beta warns again: the warning is kept by the build's signing time.
    @Test func aNewBetaWarnsAgain() {
        var s = mainMenu()
        s.betaWarned = beta.signed
        send(&s, .betaBuild(beta), now: day27)
        #expect(s.top.screen == .main)
        let next = BetaBuild(signed: beta.signed + 20 * BetaBuild.day)
        send(&s, .betaBuild(next), now: next.warnsAt)
        #expect(s.top.screen == .betaSoon && s.betaWarned == next.signed)
    }

    /// Change 234: on day 30 the ended screen replaces everything and the song stops. Only the
    /// wheel and its rows work: no MENU, no playback.
    @Test func anEndedBetaStopsPlaybackAndTakesOnlyItsRows() {
        var s = playing()
        s.beta = beta
        #expect(send(&s, .tick, now: day30) == [.stop, .showWindow])  // card AN.1, 348: a hidden myPod shows
        #expect(s.stack == [Frame(screen: .betaEnded)] && s.current == nil && !s.isPlaying)
        #expect(s.rows(for: s.top) == [.getNewBeta, .quit] && s.betaDue == 0)
        for action in [Action.menu, .play, .next, .prev, .toggleShuffle, .launch, .spotifyAppFound(false), .expire] {
            #expect(send(&s, action, now: day30).isEmpty)
            #expect(s.stack == [Frame(screen: .betaEnded)])
        }
        // Card AN.1: the menu bar icon still hides and shows myPod over the end.
        #expect(send(&s, .menuBarClick(shown: true), now: day30) == [.hideWindow])
        #expect(send(&s, .menuBarClick(shown: false), now: day30) == [.showWindow])
        #expect(send(&s, .closeWindow, now: day30) == [.hideWindow])  // ⌘W too
        #expect(send(&s, .select, now: day30) == [.getNewBeta])
        #expect(s.top.screen == .betaEnded)  // it stays
        #expect(send(&s, .wheel(1), .select, now: day30) == [.quit])
    }

    /// Change 234: a beta that has ended at launch shows the ended screen, with no login.
    @Test func aBetaEndedAtLaunchShowsOnlyTheEnd() {
        var s = afterSetup()
        #expect(send(&s, .betaBuild(beta), .launch, now: day30) == [.showWindow])  // AN.1, 348: the end shows myPod
        #expect(s.stack == [Frame(screen: .betaEnded)] && s.betaWarned == nil)
    }

    /// An ad-hoc build is no beta: nothing is due, and it never ends.
    @Test func anAdHocBuildNeverEnds() {
        var s = mainMenu()
        send(&s, .betaBuild(nil), .tick, now: day30 + 365 * BetaBuild.day)
        #expect(s.beta == nil && s.betaDue == 0 && s.top.screen == .main)
    }

    /// A reset keeps the build: it is the app, not the account.
    @Test func aResetKeepsTheBeta() {
        var s = mainMenu()
        send(&s, .betaBuild(beta), .reset)
        #expect(s.beta == beta)
    }

    @Test func theWarningIsSavedWithTheSettings() {
        let store = FakeSettings()
        var saved = Settings()
        #expect(Settings(from: store).betaWarned == nil)
        saved.betaWarned = 1234.5
        saved.save(to: store)
        #expect(Settings(from: store).betaWarned == 1234.5)
    }
}

/// Jason 12-06 (launch prep): a launch build (`MyPodLaunch` in Info.plist) has no day-27
/// warning, no day-30 end and no "A fresh beta is out" notice. It keeps its build number.
@Suite struct LaunchBuildTests {
    let launch = BetaBuild(signed: 1000, number: 600, launch: true)

    @Test func aLaunchBuildNeverWarnsNorEnds() {
        var s = mainMenu()
        #expect(send(&s, .betaBuild(launch)).isEmpty)  // no check for a newer build
        #expect(s.beta == launch && s.timedBeta == nil && s.betaDue == 0)
        for now in [launch.warnsAt + 1, launch.endsAt + 1, launch.endsAt + 400 * BetaBuild.day] {
            send(&s, .tick, now: now)
            #expect(s.top.screen == .main && s.stack.count == 1 && s.betaWarned == nil)
        }
    }

    @Test func aLaunchBuildShowsNoNewBuildNotice() {
        var s = mainMenu()
        s.touched = false
        s.newBeta = 700  // a newer build saved before
        send(&s, .betaBuild(launch), .latestBeta(701), .tick)
        #expect(s.top.screen == .main && s.betaNoticed == nil && s.betaDue == 0)
    }

    /// A beta is as before.
    @Test func aBetaStillWarnsAndEnds() {
        var s = mainMenu()
        let beta = BetaBuild(signed: 1000, number: 600)
        #expect(send(&s, .betaBuild(beta)) == [.checkLatestBeta])
        #expect(s.timedBeta == beta && s.betaDue == beta.warnsAt)
        send(&s, .tick, now: beta.warnsAt + 1)
        #expect(s.top.screen == .betaSoon)
    }
}
