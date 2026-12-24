import Testing
@testable import ClasifyCore

/// Paid flow, spec D (Jason 02:00 JST 12-07): one button, "Join myPod". It opens the join page,
/// the screen waits in place and checks the server, and "It's yours." plays the stopped song.
@Suite struct PayJoinTests {
    let launch = BetaBuild(signed: 1000, number: 600, launch: true)

    /// The pay screen over Focus: the last free song (Focus track 0) ended at `now` 100.
    func payScreen() -> AppState {
        var s = playing(0)
        s.beta = launch
        s.activated = false
        s.freeSongs = ["f5", "f6", "f0"]
        let fx = send(&s, .trackEnded(generation: s.playGen))
        #expect(s.top.screen == .pay && s.payStep == .join && s.payOpenedAt == 100)
        #expect(checks(fx) == 1)  // the pay screen asks the server as it opens
        send(&s, .activation(.locked, request: s.activateRequest))  // not paid
        return s
    }

    /// Center (or a click, which the skin sends as `.select`) opens the join page and waits.
    func waiting() -> AppState {
        var s = payScreen()
        #expect(send(&s, .select) == [.openJoinPage(flow: 1)])
        #expect(s.payStep == .waiting && s.browserLeads)
        return s
    }

    func checks(_ fx: [Effect]) -> Int { fx.filter { if case .checkActivation = $0 { true } else { false } }.count }

    @Test func theWheelAndThePlayKeysDoNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWheelAndThePlayKeysDoNothing") }

        var s = payScreen()
        let fx = send(&s, .wheel(3), .play, .next, .prev, .toggleShuffle, .cycleRepeat)
        #expect(fx.isEmpty && s.top.screen == .pay && s.payStep == .join && s.current == nil)
    }

    /// Jason 23:50 JST 12-07: the lock stays. MENU keeps the pay screen (it asks the server
    /// once more); nothing plays and nothing under it starts.
    @Test func menuKeepsTheLockedPayScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) menuKeepsTheLockedPayScreen") }

        var s = payScreen()
        let fx = send(&s, .menu, now: 110)
        #expect(s.top.screen == .pay && s.payStep == .join && s.payResume == TrackRef(playlist: "focus", track: "f0"))
        #expect(checks(fx) == 1)
        send(&s, .activation(.locked, request: s.activateRequest), now: 110.5)
        #expect(send(&s, .menu, .wheel(1), .select, now: 111) == [.openJoinPage(flow: 1)] && s.payStep == .waiting)
        #expect(s.top.screen == .pay)
    }

    /// The checks: every 3 s in minute 1, 10 s to minute 3, then 60 s up to 1 hour. Then the
    /// wait ends: "Join myPod" shows again, and no more timer checks.
    @Test func theWaitChecksTheServer() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWaitChecksTheServer") }

        #expect(payCheckDelay(elapsed: 0) == 3 && payCheckDelay(elapsed: 59) == 3)
        #expect(payCheckDelay(elapsed: 60) == 10 && payCheckDelay(elapsed: 179) == 10)
        #expect(payCheckDelay(elapsed: 180) == 60 && payCheckDelay(elapsed: 3599) == 60 && payCheckDelay(elapsed: 3600) == nil)
        var s = waiting()
        #expect(!s.payDue(at: 102) && s.payDue(at: 103) && s.tickDue(at: 103))
        #expect(checks(send(&s, .tick, now: 102)) == 0)
        #expect(checks(send(&s, .tick, now: 103)) == 1 && s.payCheckAt == 106)
        send(&s, .activation(.locked, request: s.activateRequest), now: 103.5)  // still no payment
        #expect(s.payStep == .waiting)
        #expect(checks(send(&s, .tick, now: 106)) == 1)
        send(&s, .activation(.locked, request: s.activateRequest), now: 106.5)
        #expect(checks(send(&s, .tick, now: 170)) == 1 && s.payCheckAt == 180)  // minute 2: 10 s
        send(&s, .activation(.locked, request: s.activateRequest), now: 170.5)
        #expect(checks(send(&s, .tick, now: 3600)) == 1 && s.payCheckAt == 3660)  // after minute 3: 60 s
        send(&s, .activation(.locked, request: s.activateRequest), now: 3600.5)
        #expect(checks(send(&s, .tick, now: 3660)) == 1 && s.payCheckAt == 3700)  // the last check, at the hour
        send(&s, .activation(.locked, request: s.activateRequest), now: 3660.5)
        let fx = send(&s, .tick, now: 3700)
        #expect(s.top.screen == .pay && s.payStep == .join && !s.payDue(at: 9999))
        #expect(checks(fx) == 1)  // one last check, as after a Cancel
        send(&s, .activation(.locked, request: s.activateRequest), now: 3700.5)
        #expect(checks(send(&s, .tick, now: 3800)) == 0)
    }

    /// The pay screen asks the server when it opens, after Cancel, after MENU and when myPod
    /// comes to the front, while this launch build is not joined. An `active` answer on the
    /// pay screen gives "It's yours."; elsewhere it only ends the song count.
    @Test func theServerIsAskedOnOpenCancelCloseAndFront() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theServerIsAskedOnOpenCancelCloseAndFront") }

        var s = waiting()
        #expect(checks(send(&s, .menu, now: 110)) == 1 && s.payStep == .join)  // Cancel
        send(&s, .activation(.active(), request: s.activateRequest), now: 110.5)  // paid just before
        #expect(s.payStep == .joined && s.activated)
        s = waiting()
        send(&s, .menu, now: 110)
        send(&s, .activation(.locked, request: s.activateRequest), now: 110.5)
        #expect(checks(send(&s, .menu, now: 120)) == 1 && s.top.screen == .pay)  // MENU: the lock stays
        send(&s, .activation(.locked, request: s.activateRequest), now: 120.5)
        #expect(checks(send(&s, .checkActivation, now: 122)) == 0)  // 5 s from the last check
        #expect(checks(send(&s, .checkActivation, now: 130)) == 1)  // myPod came to the front
        send(&s, .activation(.active(), request: s.activateRequest), now: 130.5)  // paid in the browser
        #expect(s.activated && s.payStep == .joined && !s.payGated)
        #expect(checks(send(&s, .checkActivation, now: 200)) == 0)  // joined: no more checks
        // A beta build keeps its Activate checks only.
        var beta = playing(0)
        beta.activated = false
        #expect(checks(send(&beta, .checkActivation, now: 200)) == 0)
    }

    /// Codex on #604: Cancel while a check is on its way sends no second check; that answer counts.
    @Test func cancelKeepsTheCheckOnItsWay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) cancelKeepsTheCheckOnItsWay") }

        var s = waiting()
        #expect(checks(send(&s, .tick, now: 103)) == 1)
        let request = s.activateRequest
        #expect(checks(send(&s, .select, now: 104)) == 0 && s.payStep == .join)  // Cancel
        #expect(checks(send(&s, .select, .select, now: 105)) == 0)  // Join, Cancel again
        send(&s, .activation(.active(), request: request), now: 105.5)
        #expect(s.payStep == .joined && s.activated)
    }

    /// Back from the browser while waiting: the check goes at once.
    @Test func theFrontAsksAtOnceWhileWaiting() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFrontAsksAtOnceWhileWaiting") }

        var s = waiting()
        #expect(checks(send(&s, .checkActivation, now: 101)) == 1)
    }

    /// Cancel by center or MENU: back to "Join myPod", no more checks, and a late page or answer does nothing.
    @Test func cancelStopsTheWait() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) cancelStopsTheWait") }

        for key in [Action.select, .menu] {
            var s = waiting()
            send(&s, key)
            #expect(s.top.screen == .pay && s.payStep == .join)
            #expect(!s.payDue(at: 200) && checks(send(&s, .tick, now: 200)) == 0)
            send(&s, .joinFailed(flow: 1))  // from the press before the Cancel
            #expect(s.payStep == .join)
        }
    }

    /// The page did not open: the error line, and a new press tries again.
    @Test func aFailedPageShowsTheErrorLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedPageShowsTheErrorLine") }

        var s = waiting()
        send(&s, .joinFailed(flow: 1))
        #expect(s.payStep == .failed && !s.payDue(at: 200))
        #expect(send(&s, .select) == [.openJoinPage(flow: 2)] && s.payStep == .waiting)
    }

    /// "It's yours." for 2.4 s, then the stopped song plays.
    @Test func anUnlockPlaysTheStoppedSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anUnlockPlaysTheStoppedSong") }

        var s = waiting()
        send(&s, .tick, now: 103)
        let fx = send(&s, .activation(.active(), request: s.activateRequest), now: 104)
        #expect(s.payStep == .joined && s.activated && fx.contains(.showWindow) && !s.browserLeads)
        #expect(send(&s, .select, .menu, now: 105).isEmpty && s.payStep == .joined)  // it holds
        #expect(!s.payDue(at: 106.3) && s.payDue(at: 104 + payJoinedBeat))
        send(&s, .tick, now: 106.3)
        #expect(s.top.screen == .pay)
        let played = send(&s, .tick, now: 104 + payJoinedBeat)
        #expect(s.top.screen == .now && s.current == TrackRef(playlist: "focus", track: "f0") && s.isPlaying)
        #expect(played.contains { if case .load(let id, _, let autoplay, _) = $0 { id == "f0" && autoplay } else { false } })
        #expect(s.stack.map(\.screen) == [.main, .playlists, .tracks(playlist: "focus"), .now])
        #expect(s.freeSongs.count == freeSongLimit && !s.payGated)  // the count stays
    }

    /// Codex on #599: "It's yours." over a list still loading: that list goes, Now Playing shows.
    @Test func anUnlockOverALoadingListDropsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anUnlockOverALoadingListDropsIt") }

        var s = playing(0)
        s.beta = launch
        s.activated = false
        s.freeSongs = ["f5", "f6", "f0"]
        s.stack.removeAll { $0.screen == .now }  // browsing while the last free song plays
        let below = s.stack
        s.tok += 1
        s.stack.append(Frame(screen: .tracks(playlist: "other"), loading: true, token: s.tok))
        send(&s, .trackEnded(generation: s.playGen), .select)
        send(&s, .tick, now: 103)
        send(&s, .activation(.active(), request: s.activateRequest), now: 104)
        let fx = send(&s, .tick, now: 104 + payJoinedBeat)
        #expect(s.top.screen == .now && s.stack.dropLast().map(\.screen) == below.map(\.screen))
        #expect(!fx.contains { if case .fetchTracks = $0 { true } else { false } })
    }

    /// Codex on #599: after the free songs, a launch adopts only a counted song from Spotify.
    @Test func aLaunchAdoptsOnlyACountedSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLaunchAdoptsOnlyACountedSong") }

        for (id, adopts) in [("x9", false), ("f6", true)] {
            var s = payScreen()
            s.stack.removeLast()  // a launch: the pay screen comes at the next tick
            send(&s, .adopted(track: id, playlist: nil, playing: false, position: 30, generation: s.playGen))
            #expect((s.current != nil) == adopts)
            if !adopts { #expect(send(&s, .play).allSatisfy { $0 != .resume }) }
        }
    }

    /// No Mac limit (Jason 17:02 JST 12-07): an old "macs" answer is unknown, so a failure, and
    /// the wait goes on. MENU on the pay screen cancels; the locked pay screen stays.
    @Test func noThreeMacsScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noThreeMacsScreen") }

        #expect(Activation(status: 200, json: ["state": "macs", "email": "s***@example.com"]) == .offline)
        var s = waiting()
        send(&s, .activation(.offline, request: s.activateRequest))
        #expect(s.payStep == .waiting && s.top.screen == .pay)
        send(&s, .menu)  // Cancel
        #expect(s.payStep == .join)
        send(&s, .menu)
        #expect(s.top.screen == .pay && s.payStep == .join)
    }

    /// The store gets the join page's URL from the activator and opens it; a failure comes back.
    @MainActor @Test func theStoreOpensTheJoinPage() async {
        for page in ["https://getmypod.app/activate/?d=code", nil] {
            let env = Dependencies(now: { 100 }, random: { _ in 0 })
            let store = Store(player: FakePlayer(), library: FakeLibrary(), state: payScreen(), env: env, activator: FakeActivator(page: page))
            let opened = Count()
            store.onOpenActivatePage = { url in opened.n += 1; opened.url = url }
            store.send(.select)
            var tries = 0
            while tries < 200, opened.n == 0, store.state.payStep != .failed {
                tries += 1
                try? await Task.sleep(for: .milliseconds(10))
            }
            if page != nil {
                #expect(opened.n == 1 && opened.url == "https://getmypod.app/join/?d=code" && store.state.payStep == .waiting)
            } else {
                #expect(opened.n == 0 && store.state.payStep == .failed)
            }
        }
    }
}
