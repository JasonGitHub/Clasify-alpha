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
        send(&s, .trackEnded(generation: s.playGen))
        #expect(s.top.screen == .pay && s.payStep == .join && s.payOpenedAt == 100)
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
        var s = payScreen()
        let fx = send(&s, .wheel(3), .play, .next, .prev, .toggleShuffle, .cycleRepeat)
        #expect(fx.isEmpty && s.top.screen == .pay && s.payStep == .join && s.current == nil)
    }

    /// MENU closes the pay screen; browsing stays free, and the next song start asks again.
    @Test func menuClosesThePayScreenAndTheNextStartAsksAgain() {
        var s = payScreen()
        send(&s, .menu)
        #expect(s.top.screen == .tracks(playlist: "focus") && s.payResume == nil)
        send(&s, .wheel(1), .menu, .select)  // browsing works
        #expect(s.top.screen != .pay)
        s = payScreen()
        send(&s, .menu)
        let fx = send(&s, .wheel(1), .select)
        #expect(s.top.screen == .pay && !fx.contains { if case .load = $0 { true } else { false } })
    }

    /// Codex on #599: a list read that ends under the pay screen is dropped, so MENU starts it again.
    @Test func menuRestartsAListReadDroppedUnderThePayScreen() {
        var s = playing(0)
        s.beta = launch
        s.activated = false
        s.freeSongs = ["f5", "f6", "f0"]
        s.tok += 1
        s.stack.append(Frame(screen: .tracks(playlist: "other"), loading: true, token: s.tok))
        let old = s.tok
        send(&s, .trackEnded(generation: s.playGen))
        #expect(s.top.screen == .pay)
        send(&s, .tracksLoaded(token: old, playlist: "other", tracks: []))  // dropped: not on top
        s.startOnCovers = true; s.startToken = old  // a Cover Flow start under the pay screen
        let fx = send(&s, .menu)
        #expect(s.top.screen == .tracks(playlist: "other") && s.top.loading && s.top.token != old)
        #expect(fx.contains(.fetchTracks(token: s.top.token, playlist: "other")) && s.startToken == nil && !s.startOnCovers)
        send(&s, .tracksLoaded(token: s.top.token, playlist: "other", tracks: []))
        #expect(!s.top.loading)
    }

    /// The checks: every 3 s, every 15 s after 10 minutes, until Cancel.
    @Test func theWaitChecksTheServer() {
        var s = waiting()
        #expect(!s.payDue(at: 102) && s.payDue(at: 103) && s.tickDue(at: 103))
        #expect(checks(send(&s, .tick, now: 102)) == 0)
        #expect(checks(send(&s, .tick, now: 103)) == 1 && s.payCheckAt == 106)
        send(&s, .activation(.locked, request: s.activateRequest), now: 103.5)  // still no payment
        #expect(s.payStep == .waiting)
        #expect(checks(send(&s, .tick, now: 106)) == 1)
        send(&s, .activation(.locked, request: s.activateRequest), now: 106.5)
        s.payCheckAt = 100 + payFastFor + 1
        #expect(checks(send(&s, .tick, now: 100 + payFastFor + 1)) == 1 && s.payCheckAt == 100 + payFastFor + 16)
    }

    /// Cancel by center or MENU: back to "Join myPod", no more checks, and a late page or answer does nothing.
    @Test func cancelStopsTheWait() {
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
        var s = waiting()
        send(&s, .joinFailed(flow: 1))
        #expect(s.payStep == .failed && !s.payDue(at: 200))
        #expect(send(&s, .select) == [.openJoinPage(flow: 2)] && s.payStep == .waiting)
    }

    /// "It's yours." for 2.4 s, then the stopped song plays.
    @Test func anUnlockPlaysTheStoppedSong() {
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
        for (id, adopts) in [("x9", false), ("f6", true)] {
            var s = payScreen()
            send(&s, .menu)
            send(&s, .adopted(track: id, playlist: nil, playing: false, position: 30, generation: s.playGen))
            #expect((s.current != nil) == adopts)
            if !adopts { #expect(send(&s, .play).allSatisfy { $0 != .resume }) }
        }
    }

    /// No Mac limit (Jason 17:02 JST 12-07): an old "macs" answer is unknown, so a failure, and
    /// the wait goes on. MENU on the pay screen closes it, and a late page URL opens nothing.
    @Test func noThreeMacsScreen() {
        #expect(Activation(status: 200, json: ["state": "macs", "email": "s***@example.com"]) == .offline)
        var s = waiting()
        send(&s, .activation(.offline, request: s.activateRequest))
        #expect(s.payStep == .waiting && s.top.screen == .pay)
        send(&s, .menu)  // Cancel
        let flow = s.payFlow
        send(&s, .menu)
        #expect(s.top.screen == .tracks(playlist: "focus") && s.payFlow != flow)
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
