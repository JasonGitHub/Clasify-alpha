import Testing
@testable import ClasifyCore

/// CLA-202, PR 2: the phone's setup has no Pick Your Music (Apple Music is its only service), and
/// it has no Activate and no beta notices. The Mac keeps all of them. Its body is always black
/// (Jason 13:52 JST 12-12): no Pick Your Color, so a press on Hello starts the Apple Music login.
@Suite struct PhoneSetupTests {
    /// A new phone with Apple Music, as the Store gives it (the service lock and the library's words).
    func newPhone() -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        send(&s, .libraryWords(.appleMusic))
        return s
    }

    /// The setup's events in order, and every effect, from the launch to a song that plays.
    func fullSetupAndPlay(_ s: inout AppState) -> (steps: [String], effects: [Effect]) {
        var fx: [Effect] = []
        func send(_ s: inout AppState, _ actions: Action..., now: Double) -> [Effect] {  // keeps `.track`
            let e = Dependencies(now: { now }, random: { _ in 0 })
            return reduceDeep(&s, actions, e)
        }
        fx += send(&s, .launch, .restored(token: 1, ok: false), now: 100)
        fx += send(&s, .select, now: 101)  // Hello: the Apple Music login starts
        fx += send(&s, .authDone(token: s.top.token, ok: true), now: 103)
        fx += send(&s, .tick, now: 105)  // Logged In, then Your Music
        fx += send(&s, .playlistsRefreshed([focusInfo]), now: 106)
        fx += send(&s, .libraryCounted(LibraryCount(playlists: [focusInfo], songs: liked.tracks)), now: 107)  // `all_set` waits for it
        fx += send(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: liked.tracks), now: 110)
        fx += send(&s, .tick, now: 120)  // the main menu
        fx += send(&s, .wheel(4), .select, now: 121)  // Songs
        fx += send(&s, .tracksLoaded(token: s.top.token, playlist: Playlist.allSongsID, tracks: focus.tracks), .select, now: 121)  // CLA-223: All
        fx += send(&s, .play, .menuBarClick(shown: true), .view3D(.turn, open: true), now: 122)
        let steps = fx.compactMap { e -> String? in
            if case .track(let event) = e, event.name == "setup_step", case .text(let step)? = event.properties["step"] { return step }
            return nil
        }
        return (steps, fx)
    }

    @Test func aPhoneSetupHasNoPickAndNoMacOrSpotifyEffect() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPhoneSetupHasNoPickAndNoMacOrSpotifyEffect") }

        var s = newPhone()
        let (steps, fx) = fullSetupAndPlay(&s)
        #expect(s.setupDone && s.service == .appleMusic && s.current != nil)
        #expect(steps == ["hello", "your_music", "all_set"])  // the Mac's values for these steps; no color step
        #expect(fx.contains(.logIn(token: 2)))
        let mac: [Effect] = [.showWindow, .hideWindow, .getSpotifyApp, .getPremium, .getNewBeta, .checkLatestBeta, .quitPlayer, .quit]
        for e in fx {
            #expect(!mac.contains(e), "\(e)")
            switch e {
            case .logInActivating, .openActivatePage, .checkActivation, .sendActivationAgain, .setVolume: Issue.record("\(e)")
            case .setService(let service) where service != .appleMusic: Issue.record("\(e)")
            case .track(let event) where ["music_pick", "service_switch", "beta_renewal"].contains(event.name): Issue.record("\(e)")
            default: break
            }
        }
    }

    @Test func theMacSetupStillPicksTheService() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacSetupStillPicksTheService") }

        var s = activatedMac()
        send(&s, .spotifyAppFound(true), .launch, .restored(token: 1, ok: false), .select, .select)
        #expect(s.top.screen == .pickMusic)
        var gated = AppState()  // not activated: the Mac still shows Activate after the login
        #expect(gated.activateGated)
        gated.platform = .phone
        #expect(!gated.activateGated)
    }

    @Test func aDeniedPromptOnHelloShowsAccessOffWithoutUseSpotify() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDeniedPromptOnHelloShowsAccessOffWithoutUseSpotify") }

        var s = newPhone()
        send(&s, .launch, .restored(token: 1, ok: false), .select)
        #expect(s.top.screen == .hello && s.top.token == 2)
        send(&s, .accessDenied(token: 1))  // an older attempt
        #expect(s.top.screen == .hello)
        send(&s, .accessDenied(token: 2))
        #expect(s.stack == [Frame(screen: .accessOff)] && s.rows(for: s.top) == [.openPrivacy])
        #expect(AppState().rows(for: Frame(screen: .accessOff)) == [.openPrivacy, .useSpotify])  // the Mac
        // MENU does nothing there (card BM), so it never leads to a color pick. Back from
        // System Settings with access, setup goes on.
        send(&s, .menu, .menu)
        #expect(s.stack == [Frame(screen: .accessOff)])
        #expect(send(&s, .activated).contains(.restoreSession(token: 4)))
        send(&s, .restored(token: 4, ok: true))
        #expect(!s.stack.contains { $0.screen == .color || $0.screen == .accessOff })
    }

    @Test func thePhoneHasNoColorPickAndTheMacKeepsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneHasNoColorPickAndTheMacKeepsIt") }

        var s = newPhone()
        send(&s, .launch, .restored(token: 1, ok: false))
        #expect(s.top.screen == .hello)
        #expect(send(&s, .select).contains(.logIn(token: 2)))  // no Pick Your Color
        #expect(s.stack.count == 1 && s.top.screen == .hello && s.top.token == 2 && s.color == .black)
        send(&s, .menu)
        #expect(s.top.screen == .hello)
        var mac = activatedMac()
        send(&mac, .spotifyAppFound(true), .launch, .restored(token: 1, ok: false), .select)
        #expect(mac.top.screen == .color)
        var store = AppState(platform: .macStore)
        store.service = .appleMusic
        send(&store, .launch, .restored(token: 1, ok: false), .select)
        #expect(store.top.screen == .color)
    }

    @Test func noPlanOnHelloShowsThePlanScreenWithoutUseSpotify() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noPlanOnHelloShowsThePlanScreenWithoutUseSpotify") }

        var s = newPhone()
        send(&s, .launch, .restored(token: 1, ok: false), .select)
        send(&s, .notPremium(token: 2))
        #expect(s.top.screen == .premium && s.rows(for: s.top) == [.checkPremium, .getPremium])
        var mac = AppState()
        mac.service = .appleMusic
        #expect(mac.rows(for: Frame(screen: .premium)) == [.checkPremium, .getPremium, .useSpotify])
    }

    @Test func aFailedPromptAsksAgainWithTheNextPress() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedPromptAsksAgainWithTheNextPress") }

        var s = newPhone()
        send(&s, .launch, .restored(token: 1, ok: false), .select)
        send(&s, .authDone(token: 2, ok: false))
        #expect(s.top.screen == .hello && s.top.token == 0)
        #expect(send(&s, .select).contains(.logIn(token: 3)))
    }

    /// CLA-275: the phone's Settings have no Log out row. No Songs' Pick Your Music still logs
    /// out, back to Hello, whose press signs in again.
    @Test func aLogOutGoesBackToHelloAndALoginStartsAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLogOutGoesBackToHelloAndALoginStartsAgain") }

        var s = newPhone()
        _ = fullSetupAndPlay(&s)
        for _ in 0..<4 where s.top.screen != .main { send(&s, .menu) }
        s.top.sel = s.rows(for: s.top).firstIndex(of: .settings) ?? -1
        send(&s, .select)
        #expect(s.top.screen == .settings && !s.rows(for: s.top).contains(.logOut))
        s.stack = [Frame(screen: .noSongs)]
        s.top.sel = s.rows(for: s.top).firstIndex(of: .pickYourMusic) ?? -1
        #expect(send(&s, .select).contains(.logOut))
        #expect(s.stack == [Frame(screen: .hello)] && !s.signedIn)
        #expect(send(&s, .select).contains { if case .logIn = $0 { true } else { false } })
    }

    @Test func thePhoneHasNoActivateAndNoBetaNotices() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneHasNoActivateAndNoBetaNotices") }

        var s = AppState(platform: .phone)
        s.setupDone = true
        send(&s, .launch)
        #expect(s.top.screen == .main)  // a Mac that is not activated shows Activate here
        let beta = BetaBuild(signed: 1000)
        #expect(send(&s, .betaBuild(beta), now: 2000).isEmpty)
        #expect(send(&s, .latestBeta(999), .tick, now: beta.warnsAt + 1).isEmpty && s.top.screen == .main)
        #expect(send(&s, .tick, now: beta.endsAt + 1).isEmpty && s.top.screen == .main)
        var mac = mainMenu()
        #expect(send(&mac, .betaBuild(beta), now: 2000) == [.checkLatestBeta])
    }

    @MainActor @Test func theStoreReadsASavedSpotifyServiceAsAppleMusicOnThePhone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreReadsASavedSpotifyServiceAsAppleMusicOnThePhone") }

        let saved = FakeSettings()
        var settings = Settings()
        settings.service = .spotify
        settings.save(to: saved)
        #expect(Store(player: FakePlayer(), library: FakeLibrary(), settings: saved, platform: .phone).state.service == .appleMusic)
        #expect(Store(player: FakePlayer(), library: FakeLibrary(), settings: saved).state.service == .spotify)
    }

    /// CLA-202: `body.on` is on by default, but a fresh phone has no Pick Your myPod and no Body
    /// row: Hello signs in at once, and a login result on Hello finishes setup.
    @MainActor @Test func aFreshPhoneWithSavedSettingsSkipsTheBodyPick() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFreshPhoneWithSavedSettingsSkipsTheBodyPick") }

        let saved = FakeSettings()
        var s = Store(player: FakePlayer(), library: FakeLibrary(), settings: saved, platform: .phone).state
        #expect(!s.bodyOn && !s.settingsRows.contains(.body))
        send(&s, .launch, .restored(token: 1, ok: false), .arrived)  // the phone shell sends `.arrived` (#689)
        #expect(s.top.screen == .hello)
        #expect(send(&s, .select).contains(.logIn(token: 2)))  // no Pick Your myPod
        #expect(s.stack.count == 1 && s.top.screen == .hello)
        send(&s, .authDone(token: 2, ok: true))
        #expect(s.signedIn)
        #expect(Store(player: FakePlayer(), library: FakeLibrary(), settings: FakeSettings()).state.bodyOn)  // the Mac keeps it
    }

    /// CLA-202 (Phone CI picture, 12-12): Apple's access prompt came over Hello at launch. The
    /// launch's restore must not ask; only the Hello press (the login) may.
    @Test func aFreshPhoneLaunchAsksNothingAndTheHelloPressDoes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFreshPhoneLaunchAsksNothingAndTheHelloPressDoes") }

        var s = newPhone()
        let launch = send(&s, .launch)
        #expect(launch == [.restoreSession(token: 1, ask: false)] && s.top.screen == .hello)
        send(&s, .restored(token: 1, ok: false))  // Apple Music not asked yet: not signed in
        #expect(s.top.screen == .hello && !s.signedIn)
        #expect(send(&s, .select).contains(.logIn(token: 2)))  // the login shows the prompt
    }

    @Test func aSetUpPhoneWithAccessRestoresAtLaunchAsBefore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSetUpPhoneWithAccessRestoresAtLaunchAsBefore") }

        var s = newPhone()
        s.setupDone = true
        #expect(send(&s, .launch) == [.restoreSession(token: 1, ask: false)] && s.stack == [Frame(screen: .main)])
        send(&s, .restored(token: 1, ok: true))
        #expect(s.signedIn && s.stack == [Frame(screen: .main)])
    }

    @Test func aMacSwitchToAppleMusicStillAsks() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aMacSwitchToAppleMusicStillAsks") }

        var s = mainMenu()  // the Mac, on Spotify
        s.top.sel = s.rows(for: s.top).firstIndex(of: .settings) ?? -1
        send(&s, .select)
        s.top.sel = s.rows(for: s.top).firstIndex(of: .service) ?? -1
        send(&s, .select)  // Spotify -> Apple Music, applied when Settings closes
        #expect(s.top.screen == .settings && s.pendingService == .appleMusic)
        let fx = send(&s, .menu)
        #expect(s.service == .appleMusic && fx.contains(.restoreSession(token: s.authAttempt, ask: true)))
    }

    @MainActor @Test func theStorePassesTheLaunchRestoreAsNoAsking() async {
        let lib = FakeLibrary()
        let store = Store(player: FakePlayer(), library: lib, state: newPhone(), env: Dependencies(now: { 0 }, random: { _ in 0 }))
        lib.loginResult = .failed
        store.send(.launch)
        while store.state.restoring { await Task.yield() }
        #expect(lib.restoreAsks == [false] && store.state.top.screen == .hello)
    }
}
