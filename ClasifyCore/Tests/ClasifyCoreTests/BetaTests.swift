import Testing
@testable import ClasifyCore

/// Card BI v2 (CLA-96): a beta warns once on day 27 and ends on day 30. Ad-hoc builds never end.
@Suite struct BetaTests {
    let beta = BetaBuild(signed: 1000)
    var day27: Double { beta.warnsAt + 1 }
    var day30: Double { beta.endsAt + 1 }

    @Test func aBetaWarnsOnDay27AndEndsOnDay30() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBetaWarnsOnDay27AndEndsOnDay30") }

        #expect(beta.warnsAt == 1000 + 27 * 86_400)
        #expect(beta.endsAt == 1000 + 30 * 86_400)
    }

    /// Change 233: one warning over the main screens, shown once. "Get New Beta" opens the
    /// page and closes it.
    @Test func theWarningShowsOnceAndGetNewBetaClosesIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWarningShowsOnceAndGetNewBetaClosesIt") }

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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) laterAndMenuCloseTheWarning") }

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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWarningWaitsForTheMainScreens") }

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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noHintShowsOverTheWarning") }

        var s = mainMenu()
        s.hintsDone.remove(.menu)
        send(&s, .betaBuild(beta), now: day27)
        #expect(s.top.screen == .betaSoon && s.hint == nil)
        send(&s, .wheel(1), now: day27)
        #expect(s.hint == nil)
    }

    /// The warning waits while a list loads: the load ends only on its own frame.
    @Test func theWarningWaitsForALoad() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWarningWaitsForALoad") }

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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNewBetaWarnsAgain") }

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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEndedBetaStopsPlaybackAndTakesOnlyItsRows") }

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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBetaEndedAtLaunchShowsOnlyTheEnd") }

        var s = afterSetup()
        #expect(send(&s, .betaBuild(beta), .launch, now: day30) == [.showWindow])  // AN.1, 348: the end shows myPod
        #expect(s.stack == [Frame(screen: .betaEnded)] && s.betaWarned == nil)
    }

    /// An ad-hoc build is no beta: nothing is due, and it never ends.
    @Test func anAdHocBuildNeverEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAdHocBuildNeverEnds") }

        var s = mainMenu()
        send(&s, .betaBuild(nil), .tick, now: day30 + 365 * BetaBuild.day)
        #expect(s.beta == nil && s.betaDue == 0 && s.top.screen == .main)
    }

    /// A reset keeps the build: it is the app, not the account.
    @Test func aResetKeepsTheBeta() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aResetKeepsTheBeta") }

        var s = mainMenu()
        send(&s, .betaBuild(beta), .reset)
        #expect(s.beta == beta)
    }

    @Test func theWarningIsSavedWithTheSettings() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWarningIsSavedWithTheSettings") }

        let store = FakeSettings()
        var saved = Settings()
        #expect(Settings(from: store).betaWarned == nil)
        saved.betaWarned = 1234.5
        saved.save(to: store)
        #expect(Settings(from: store).betaWarned == 1234.5)
    }
}

/// Jason 12-06 (launch prep): a launch build (`MyPodLaunch` in Info.plist) has no day-27
/// warning and no day-30 end. It keeps its build number. Jason OK 17:27 JST 12-07: it checks its
/// own feed and shows the update notice ("Update"), as a beta does.
@Suite struct LaunchBuildTests {
    let launch = BetaBuild(signed: 1000, number: 600, launch: true)

    @Test func aLaunchBuildNeverWarnsNorEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLaunchBuildNeverWarnsNorEnds") }

        var s = mainMenu()
        #expect(send(&s, .betaBuild(launch)) == [.checkLatestBeta])  // its own feed (the app picks it)
        #expect(s.beta == launch && s.timedBeta == nil && s.betaDue == 0)
        for now in [launch.warnsAt + 1, launch.endsAt + 1, launch.endsAt + 400 * BetaBuild.day] {
            send(&s, .tick, now: now)
            #expect(s.top.screen == .main && s.stack.count == 1 && s.betaWarned == nil)
        }
    }

    @Test func aLaunchBuildShowsTheUpdateNoticeOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLaunchBuildShowsTheUpdateNoticeOnce") }

        var s = mainMenu()
        s.touched = false
        send(&s, .betaBuild(launch), .latestBeta(701))
        #expect(s.top.screen == .betaNew && s.betaNoticed == 701 && s.timedBeta == nil)
        #expect(send(&s, .select) == [.getNewBeta] && s.top.screen == .main)  // Get New Version
        send(&s, .latestBeta(701), .tick)
        #expect(s.top.screen == .main)  // that build does not show again
    }

    /// It never ends, so it checks also long after its 30 days; an older or the same build shows nothing.
    @Test func aLaunchBuildChecksAfter30DaysAndShowsOnlyANewerBuild() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLaunchBuildChecksAfter30DaysAndShowsOnlyANewerBuild") }

        var s = mainMenu()
        s.touched = false
        #expect(send(&s, .betaBuild(launch), now: launch.endsAt + 100 * BetaBuild.day) == [.checkLatestBeta])
        send(&s, .latestBeta(600), .tick, now: launch.endsAt + 100 * BetaBuild.day)
        #expect(s.top.screen == .main && s.betaNoticed == nil)
    }

    /// Codex on #605: a beta's saved numbers never show or hide a launch build's notice, and back.
    @Test func eachKindOfBuildKeepsItsOwnNumbers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eachKindOfBuildKeepsItsOwnNumbers") }

        var s = mainMenu()
        s.touched = false
        (s.newBeta, s.betaNoticed) = (701, 701)  // saved by a beta, from the beta feed
        send(&s, .betaBuild(launch), .tick)
        #expect(s.top.screen == .main && s.newBeta == nil && s.betaNoticed == nil && s.noticeLaunch)
        send(&s, .latestBeta(650))  // the launch feed: newer than 600, though older than the beta's 701
        #expect(s.top.screen == .betaNew && s.settings.noticeLaunch && s.settings.betaNoticed == 650)
        var next = mainMenu()
        next.touched = false
        next.settings = s.settings
        send(&next, .betaBuild(BetaBuild(signed: 1000, number: 600)), .tick)  // a beta again
        #expect(next.top.screen == .main && next.newBeta == nil && !next.noticeLaunch)
    }

    /// A beta is as before.
    @Test func aBetaStillWarnsAndEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBetaStillWarnsAndEnds") }

        var s = mainMenu()
        let beta = BetaBuild(signed: 1000, number: 600)
        #expect(send(&s, .betaBuild(beta)) == [.checkLatestBeta])
        #expect(s.timedBeta == beta && s.betaDue == beta.warnsAt)
        send(&s, .tick, now: beta.warnsAt + 1)
        #expect(s.top.screen == .betaSoon)
    }
}
