import Testing
@testable import ClasifyCore

/// Paid flow (Jason 17:25 JST 12-07): Settings has "Sign in" while this launch build is not
/// joined and "Sign out" when it is. Sign out leaves myPod and the music service.
@Suite struct SignInOutTests {
    let launch = BetaBuild(signed: 1000, number: 600, launch: true)

    /// Settings over a song that plays, in a launch build.
    func settings(joined: Bool) -> AppState {
        var s = playing(0)
        s.beta = launch
        s.activated = joined
        s.freeSongs = ["f0"]
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        s.top.sel = s.rows(for: s.top).count - 1
        return s
    }

    func checks(_ fx: [Effect]) -> Int { fx.filter { if case .checkActivation = $0 { true } else { false } }.count }

    @Test func theLastRowIsSignInOrSignOutInALaunchBuildAndLogOutInABeta() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLastRowIsSignInOrSignOutInALaunchBuildAndLogOutInABeta") }

        #expect(settings(joined: false).rows(for: Frame(screen: .settings)).last == .signIn)
        #expect(settings(joined: true).rows(for: Frame(screen: .settings)).last == .signOut)
        var beta = settings(joined: true)
        beta.beta = BetaBuild(signed: 1000, number: 600)
        let rows = beta.rows(for: Frame(screen: .settings))
        #expect(rows.last == .logOut && !rows.contains(.signIn) && !rows.contains(.signOut))
        #expect(!settings(joined: true).rows(for: Frame(screen: .settings)).contains(.logOut))
    }

    /// Sign in: the pay screen opens in its wait at once and the join page opens. The song plays on.
    @Test func signInOpensTheJoinPageAndTheSongPlaysOn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) signInOpensTheJoinPageAndTheSongPlaysOn") }

        var s = settings(joined: false)
        let fx = send(&s, .select)
        #expect(s.top.screen == .pay && s.payStep == .waiting && s.paySignIn && s.payResume == nil)
        #expect(fx.contains(.openJoinPage(flow: s.payFlow, signIn: true)) && s.isPlaying && s.current != nil)
    }

    /// Jason 22:02 JST 12-07: the Sign in door opens the join page at its Sign in step; the
    /// pay screen's Join myPod door does not. A retry after a failure keeps its door.
    @Test func eachDoorOpensItsStep() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eachDoorOpensItsStep") }

        var s = settings(joined: false)
        #expect(send(&s, .select).contains(.openJoinPage(flow: s.payFlow, signIn: true)))
        send(&s, .joinFailed(flow: s.payFlow))
        #expect(send(&s, .select).contains(.openJoinPage(flow: s.payFlow, signIn: true)))
        var wall = settings(joined: false)
        wall.stack.append(Frame(screen: .pay)); wall.payStep = .join
        #expect(send(&wall, .select) == [.openJoinPage(flow: wall.payFlow, signIn: false)])
    }

    /// The store adds `signin=1` to the page only for the Sign in door.
    @MainActor @Test func theStoreAddsTheSignInStep() async {
        for signIn in [true, false] {
            let env = Dependencies(now: { 100 }, random: { _ in 0 })
            var state = settings(joined: false)
            if !signIn { state.stack.append(Frame(screen: .pay)); state.payStep = .join }  // the pay screen's door
            let store = Store(player: FakePlayer(), library: FakeLibrary(), state: state, env: env, activator: FakeActivator(page: "https://getmypod.app/activate/?d=code"))
            let opened = Count()
            store.onOpenActivatePage = { url in opened.n += 1; opened.url = url }
            store.send(.select)
            var tries = 0
            while tries < 200, opened.n == 0 { tries += 1; try? await Task.sleep(for: .milliseconds(10)) }
            #expect(opened.url == (signIn ? "https://getmypod.app/join/?d=code&signin=1" : "https://getmypod.app/join/?d=code"))
        }
    }

    @Test func theSignInStepIsOneQueryItem() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSignInStepIsOneQueryItem") }

        #expect(OpenLink.signInPage("https://getmypod.app/join/?d=abc") == "https://getmypod.app/join/?d=abc&signin=1")
        #expect(OpenLink.signInPage("https://getmypod.app/join/") == "https://getmypod.app/join/?signin=1")
    }

    /// Cancel (center or MENU) goes back to Settings, not to "Join myPod".
    @Test func cancelGoesBackToSettings() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) cancelGoesBackToSettings") }

        for key in [Action.select, .menu] {
            var s = settings(joined: false)
            send(&s, .select)
            let flow = s.payFlow
            send(&s, key)
            #expect(s.top.screen == .settings && !s.paySignIn && s.payFlow != flow)
            #expect(!s.payDue(at: 500))
        }
    }

    /// "It's yours.", then Now Playing for the song that plays; with no song, Settings.
    @Test func afterItsYoursNowPlayingShows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterItsYoursNowPlayingShows") }

        var s = settings(joined: false)
        send(&s, .select)
        send(&s, .activation(.active(), request: s.activateRequest), now: 101)
        #expect(s.payStep == .joined && s.activated)
        send(&s, .tick, now: 101 + payJoinedBeat)
        #expect(s.stack.map(\.screen) == [.main, .settings, .now] && s.isPlaying)
        var none = settings(joined: false)
        none.current = nil
        send(&none, .select)
        send(&none, .activation(.active(), request: none.activateRequest), now: 101)
        send(&none, .tick, now: 101 + payJoinedBeat)
        #expect(none.stack.map(\.screen) == [.main, .settings])
        #expect(none.rows(for: none.top).last == .signOut)
    }

    /// Sign out asks first, with Cancel first. Cancel keeps everything.
    @Test func signOutAsksFirst() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) signOutAsksFirst") }

        var s = settings(joined: true)
        send(&s, .select)
        #expect(s.top.screen == .confirm && s.rows(for: s.top) == [.cancel, .confirmSignOut] && s.top.sel == 0)
        send(&s, .select)
        #expect(s.top.screen == .settings && s.activated && !s.signOutPending)
    }

    /// Sign out: the mark, a full free count, the server call and the music service log out.
    @Test func signOutLeavesMyPodAndTheMusicService() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) signOutLeavesMyPodAndTheMusicService") }

        var s = settings(joined: true)
        let fx = send(&s, .select, .wheel(1), .select)
        #expect(!s.activated && s.signOutPending && s.payGated && s.freeSongs.count == freeSongLimit)
        #expect(s.freeSongs.dropFirst().allSatisfy { $0.hasPrefix("out.") })
        #expect(fx.contains(.signOutOfMyPod) && fx.contains(.logOut) && !s.signedIn && s.current == nil)
        #expect(s.payRejoin)  // CTO 12-08: the pay screen asks it to join again, as after a refund
    }

    /// CTO 12-08: a Mac that used its free songs before it joined gets one "out." mark, so it
    /// is asked to join again too, also after a restart. A join ends it; a Mac never joined has none.
    @Test func aFullCountSignOutStillAsksToJoinAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFullCountSignOutStillAsksToJoinAgain") }

        var s = settings(joined: true)
        s.freeSongs = ["f5", "f6", "f7"]
        send(&s, .select, .wheel(1), .select)
        #expect(s.freeSongs == ["f5", "f6", "f7", "out.3"] && s.payRejoin && s.payGated)
        let store = FakeSettings()
        s.settings.save(to: store)
        #expect(Settings(from: store).freeSongs == ["f5", "f6", "f7", "out.3"])
        var again = settings(joined: true)  // signed in again ("It's yours."): the count no longer gates
        again.freeSongs = s.freeSongs
        #expect(!again.payGated && !again.freeCounts)
        send(&again, .select, .wheel(1), .select)  // a second Sign out adds no second mark
        #expect(again.freeSongs.filter(isRejoinMark).count == 1 && again.payRejoin)
        var never = settings(joined: false)
        never.freeSongs = ["f5", "f6", "f7"]
        #expect(!never.payRejoin && never.payGated)
    }

    /// While the mark is set, an `active` status does not join this Mac, and the pay screen does
    /// not ask. The call goes again at the next start and before the join page; `ok` clears it.
    @Test func theMarkHoldsUntilTheServerKnows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMarkHoldsUntilTheServerKnows") }

        var s = settings(joined: true)
        send(&s, .select, .wheel(1), .select)
        send(&s, .signedOutOfMyPod(ok: false))
        #expect(s.signOutPending)
        send(&s, .activation(.active(), request: nil))
        #expect(!s.activated)
        #expect(send(&s, .launch).contains(.signOutOfMyPod))
        var page = settings(joined: false)
        page.signOutPending = true
        let fx = send(&page, .select)
        #expect(fx.contains(.signOutOfMyPod) && !fx.contains(.openJoinPage(flow: page.payFlow, signIn: true)))
        #expect(checks(send(&page, .menu, now: 200)) == 0)  // closePay asks nothing while marked
        send(&s, .signedOutOfMyPod(ok: true))
        #expect(!s.signOutPending)
        send(&s, .activation(.active(), request: nil))
        #expect(s.activated)
    }

    /// Codex on #608: with the mark set, the join page opens only after the sign-out's answer;
    /// a failed one shows the error line. A late answer after Cancel opens nothing.
    @Test func joinWaitsForTheSignOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) joinWaitsForTheSignOut") }

        var s = settings(joined: false)
        s.signOutPending = true
        send(&s, .select)
        #expect(s.payStep == .waiting && s.payJoinHeld == s.payFlow)
        #expect(send(&s, .signedOutOfMyPod(ok: true)).contains(.openJoinPage(flow: s.payFlow, signIn: true)) && !s.signOutPending)
        var failed = settings(joined: false)
        failed.signOutPending = true
        send(&failed, .select)
        send(&failed, .signedOutOfMyPod(ok: false))
        #expect(failed.payStep == .failed && failed.signOutPending)
        var canceled = settings(joined: false)
        canceled.signOutPending = true
        send(&canceled, .select, .menu)
        #expect(!send(&canceled, .signedOutOfMyPod(ok: true)).contains { if case .openJoinPage = $0 { true } else { false } })
    }

    /// Codex on #608: a status answer asked before Sign out cannot join the Mac again.
    @Test func signOutDropsAnOlderAnswer() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) signOutDropsAnOlderAnswer") }

        var s = settings(joined: true)
        s.activateRequest = 7
        send(&s, .select, .wheel(1), .select)
        send(&s, .signedOutOfMyPod(ok: true))
        send(&s, .activation(.active(), request: 7))
        #expect(!s.activated)
    }

    /// Codex on #608: a Mac that used all its free songs before it paid, then got a refund.
    @Test func aRefundAfterAllFreeSongsAsksToJoinAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRefundAfterAllFreeSongsAsksToJoinAgain") }

        var s = playing(0)
        s.beta = BetaBuild(signed: 1000, number: 600, launch: true)
        s.activated = true
        s.freeSongs = ["f5", "f6", "f0"]
        send(&s, .activation(.locked, request: nil))
        #expect(s.payRejoin && s.top.screen == .pay)
        send(&s, .activation(.locked, request: nil))
        #expect(s.freeSongs.filter { $0.hasPrefix("locked.") }.count == 1)  // one mark only
    }

    /// A refund lock: the pay screen says "Join myPod again"; a plain wall does not.
    @Test func aRefundLockAsksToJoinAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRefundLockAsksToJoinAgain") }

        var s = AppState()
        #expect(!s.payRejoin)
        s.freeSongs = ["a", "locked.1", "locked.2"]
        #expect(s.payRejoin)
    }

    /// Codex on #608: the extra "locked." mark past a full free count survives a restart;
    /// any other entry past the limit does not.
    @Test func theRefundMarkSurvivesARestart() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRefundMarkSurvivesARestart") }

        let store = FakeSettings()
        var saved = Settings()
        saved.freeSongs = ["a", "b", "c", "locked.3"]
        saved.save(to: store)
        #expect(Settings(from: store).freeSongs == ["a", "b", "c", "locked.3"])
        saved.freeSongs = ["a", "b", "c", "d"]
        saved.save(to: store)
        #expect(Settings(from: store).freeSongs == ["a", "b", "c"])
    }

    /// Codex on #608: one `/v1/signout` call at a time. Cancel and Join again while the call
    /// runs sends no second call, so no later answer can undo the join.
    @Test func oneSignOutCallAtATime() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) oneSignOutCallAtATime") }

        var s = settings(joined: false)
        s.signOutPending = true
        #expect(send(&s, .select).contains(.signOutOfMyPod) && s.signOutInFlight)
        send(&s, .menu)
        #expect(!send(&s, .select).contains(.signOutOfMyPod))
        #expect(!send(&s, .launch).contains(.signOutOfMyPod))
        #expect(send(&s, .signedOutOfMyPod(ok: true)).contains(.openJoinPage(flow: s.payFlow, signIn: true)))
        #expect(!s.signOutInFlight)
    }

    /// Codex on #608: after a restart with the mark, the launch check (asked before `.launch`)
    /// and any check asked while the call runs cannot join the Mac after the answer.
    @Test func theRetryDropsOlderStatusAnswers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRetryDropsOlderStatusAnswers") }

        var s = settings(joined: false)
        s.signOutPending = true
        let launchCheck = s.activateRequest
        #expect(send(&s, .launch).contains(.signOutOfMyPod) && s.activateRequest != launchCheck)
        let during = s.activateRequest
        send(&s, .signedOutOfMyPod(ok: true))
        #expect(!s.signOutPending && s.activateRequest != during)
        send(&s, .activation(.active(), request: during))
        #expect(!s.activated)
    }

    @Test func theMarkIsSaved() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMarkIsSaved") }

        let store = FakeSettings()
        var saved = Settings()
        saved.signOutPending = true
        saved.save(to: store)
        #expect(store.values["pay.signedOut"] == "true" && Settings(from: store).signOutPending)
        saved.signOutPending = false
        saved.save(to: store)
        #expect(store.values["pay.signedOut"] == nil && !Settings(from: store).signOutPending)
    }

    /// The store calls the activator's `/v1/signout` and sends the answer back.
    @MainActor @Test func theStoreSignsOutOnTheServer() async {
        for ok in [true, false] {
            var state = settings(joined: true)
            state.signOutPending = true
            var activator = FakeActivator(page: nil)
            activator.signOutOK = ok
            let env = Dependencies(now: { 100 }, random: { _ in 0 })
            let store = Store(player: FakePlayer(), library: FakeLibrary(), state: state, env: env, activator: activator)
            store.send(.launch)
            var tries = 0
            while tries < (ok ? 200 : 20), store.state.signOutPending {  // a failure keeps the mark
                tries += 1
                try? await Task.sleep(for: .milliseconds(10))
            }
            #expect(store.state.signOutPending == !ok)
        }
    }
}
