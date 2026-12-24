import Testing
@testable import ClasifyCore

/// Card BM (CLA-103): the Settings "Service" row, and the switch between Spotify and Apple Music.
@Suite struct ServiceSwitchTests {
    /// Opens Settings from the main menu. The Service row is the first row (change 256).
    func openSettings(_ s: inout AppState) {
        for _ in 0..<8 where s.top.screen != .main { send(&s, .menu) }
        s.top.sel = s.rows(for: s.top).firstIndex(of: .settings) ?? -1
        send(&s, .select)
    }

    /// Change 256: each Select flips the shown value, like Shuffle. Nothing switches until
    /// the user leaves Settings, and back on the old value nothing happens.
    @Test func serviceRowFlipsAndNothingHappensOnTheOldValue() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) serviceRowFlipsAndNothingHappensOnTheOldValue") }

        var s = playing()
        openSettings(&s)
        #expect(s.top.screen == .settings && s.rows(for: s.top).first == .service && s.top.sel == 0)
        #expect(send(&s, .select) == [])
        #expect(s.pendingService == .appleMusic && s.service == .spotify && s.isPlaying)
        send(&s, .select)
        #expect(s.pendingService == .local)  // card CR: the third service
        send(&s, .select)
        #expect(s.pendingService == .spotify)
        #expect(send(&s, .menu) == [])  // back on Spotify: nothing happens
        #expect(s.top.screen == .main && s.pendingService == nil && s.isPlaying && s.service == .spotify)
    }

    /// Change 260: leaving Settings with the other service stops the old one and clears its
    /// library. The new service is set before its login, and nothing plays by itself. With
    /// its stored login, its main menu opens at the top.
    @Test func leavingSettingsSwitchesTheService() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) leavingSettingsSwitchesTheService") }

        var s = playing()
        openSettings(&s)
        send(&s, .select)
        let fx = send(&s, .menu)
        #expect(fx == [.stop, .setService(.appleMusic), .restoreSession(token: s.authAttempt)])
        #expect(s.service == .appleMusic && s.pendingService == nil)
        #expect(s.current == nil && !s.isPlaying)
        #expect(s.library.isEmpty && !s.signedIn)
        #expect(s.top.screen == .login && s.restoring)  // "Signing in…"
        send(&s, .restored(token: s.authAttempt, ok: true))
        #expect(s.stack.count == 1 && s.top.screen == .main && s.top.sel == 0)
        #expect(s.current == nil && !s.isPlaying && s.signedIn)  // no empty Now Playing
        // Back to Spotify the same way, past On This Mac.
        openSettings(&s)
        send(&s, .select, .select)
        #expect(send(&s, .menu) == [.setService(.spotify), .restoreSession(token: s.authAttempt)])
        #expect(s.service == .spotify)
    }

    /// CLA-168: on Apple Music the volume bar is the Mac's own volume, as the engine reports it.
    /// Spotify's volume is kept, and comes back on the switch back. On Spotify a report does nothing.
    @Test func theSpotifyVolumeSurvivesAnAppleMusicSession() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSpotifyVolumeSurvivesAnAppleMusicSession") }

        var s = playing()
        send(&s, .volumeReported(20))
        #expect(s.volume == 60)  // Spotify: not the Mac's volume
        s.volume = 35
        openSettings(&s)
        send(&s, .select, .menu)
        send(&s, .restored(token: s.authAttempt, ok: true))
        #expect(s.service == .appleMusic)
        send(&s, .volumeReported(80))
        #expect(s.volume == 80)
        send(&s, .volumeReported(130))
        #expect(s.volume == 100)
        openSettings(&s)
        send(&s, .select, .select)  // past On This Mac
        #expect(send(&s, .menu) == [.setService(.spotify), .restoreSession(token: s.authAttempt)])
        #expect(s.volume == 35 && s.spotifyVolume == 35)
    }

    /// Change 256: a service with no stored login shows its login screen after the switch.
    @Test func aServiceWithNoLoginShowsItsLogin() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aServiceWithNoLoginShowsItsLogin") }

        var s = mainMenu()
        openSettings(&s)
        send(&s, .select, .menu)
        send(&s, .restored(token: s.authAttempt, ok: false))
        #expect(s.stack.count == 1 && s.top.screen == .login && !s.restoring && !s.signedIn)
        #expect(s.service == .appleMusic)
    }

    /// A press that was not applied does not stay for the next time Settings opens.
    @Test func anOldPressDoesNotStay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOldPressDoesNotStay") }

        var s = mainMenu()
        openSettings(&s)
        send(&s, .select)
        send(&s, .expire)  // the session ended while Settings showed
        #expect(s.pendingService == nil && s.service == .spotify)
        s = mainMenu()
        s.pendingService = .appleMusic  // as if left from before
        openSettings(&s)
        #expect(s.pendingService == nil)
    }

    /// Change 257: the first run picks the service after the color. Apple Music asks macOS at
    /// once, over this screen (258); after Allow, "You’re in" as after a Spotify login.
    @Test func pickYourMusicAsksMacOSForAppleMusic() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) pickYourMusicAsksMacOSForAppleMusic") }

        var s = afterSetup()
        s.setupDone = false
        send(&s, .launch, .restored(token: 1, ok: false), .select, .select)  // Hello, the color
        #expect(s.top.screen == .pickMusic)
        // No Spotify app check yet: Apple Music is on top and selected (CLA-103).
        #expect(s.rows(for: s.top) == [.pickService(.appleMusic), .pickService(.spotify), .pickService(.local)])
        #expect(s.top.sel == 0)
        #expect(send(&s, .select) == [.setService(.appleMusic), .logIn(token: 2)])
        #expect(s.service == .appleMusic && s.top.screen == .pickMusic)
        #expect(s.top.token == 2 && s.top.sel == 0)
        send(&s, .authDone(token: 2, ok: false))  // the prompt failed: a press asks again
        #expect(s.top.screen == .pickMusic && s.top.token == 0)
        #expect(send(&s, .select) == [.logIn(token: 3)])  // the service is set already
        send(&s, .authDone(token: 3, ok: true))
        #expect(s.top.screen == .loggedIn && s.signedIn)
    }

    /// CLA-103: the row order follows the Spotify app check. Found: Spotify on top and
    /// selected. Not found, or not checked yet: Apple Music on top and selected. The order is
    /// set when the screen opens, so it stays after a pick and after MENU back to it.
    @Test func pickYourMusicPutsAppleMusicFirstWithNoSpotifyApp() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) pickYourMusicPutsAppleMusicFirstWithNoSpotifyApp") }

        var found = afterSetup()
        found.setupDone = false
        send(&found, .spotifyAppFound(true), .launch, .restored(token: 1, ok: false), .select, .select)
        #expect(found.top.screen == .pickMusic && !found.appleMusicFirst && found.top.sel == 0)
        #expect(found.rows(for: found.top) == [.pickService(.spotify), .pickService(.appleMusic), .pickService(.local)])
        send(&found, .spotifyAppFound(false))  // a later report does not move the rows
        #expect(found.rows(for: found.top) == [.pickService(.spotify), .pickService(.appleMusic), .pickService(.local)])

        var unknown = afterSetup()
        unknown.setupDone = false; unknown.spotifyApp = nil
        send(&unknown, .launch, .restored(token: 1, ok: false), .select, .select)
        #expect(unknown.appleMusicFirst && unknown.top.sel == 0)
        #expect(unknown.rows(for: unknown.top) == [.pickService(.appleMusic), .pickService(.spotify), .pickService(.local)])

        var s = afterSetup()
        s.setupDone = false
        send(&s, .spotifyAppFound(false), .launch, .restored(token: 1, ok: false), .select, .select)
        #expect(s.top.screen == .pickMusic && s.appleMusicFirst && s.top.sel == 0)
        #expect(s.rows(for: s.top) == [.pickService(.appleMusic), .pickService(.spotify), .pickService(.local)])
        // Spotify is the second row. MENU on its login goes back with the same order.
        send(&s, .wheel(1), .select)
        #expect(s.service == .spotify && s.top.screen == .login)
        send(&s, .menu)
        #expect(s.top.screen == .pickMusic && s.top.sel == 1)
        #expect(s.rows(for: s.top) == [.pickService(.appleMusic), .pickService(.spotify), .pickService(.local)])
        // A pick of Apple Music, then a later check that finds the app: the order stays.
        #expect(send(&s, .wheel(-1), .select) == [.setService(.appleMusic), .logIn(token: 2)])
        send(&s, .spotifyAppFound(true))
        #expect(s.top.screen == .pickMusic && s.top.sel == 0)
        #expect(s.rows(for: s.top) == [.pickService(.appleMusic), .pickService(.spotify), .pickService(.local)])
    }

    /// Change 258: after "Don't Allow", Access is off. MENU does nothing; "Open Settings"
    /// opens System Settings, and "Use Spotify" switches to Spotify (262).
    @Test func accessOffOpensSettingsOrUsesSpotify() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) accessOffOpensSettingsOrUsesSpotify") }

        var s = afterSetup()
        s.setupDone = false
        send(&s, .launch, .restored(token: 1, ok: false), .select, .select, .select)  // Apple Music is on top
        send(&s, .accessDenied(token: 1))  // an older attempt
        #expect(s.top.screen == .pickMusic)
        #expect(send(&s, .accessDenied(token: 2)) == [])
        #expect(s.stack == [Frame(screen: .accessOff)])
        #expect(s.rows(for: s.top) == [.openPrivacy, .useSpotify])
        #expect(send(&s, .menu) == [] && s.top.screen == .accessOff)
        #expect(send(&s, .select) == [.openPrivacy])
        #expect(send(&s, .wheel(1), .select) == [.setService(.spotify), .restoreSession(token: 4)])
        #expect(s.service == .spotify && s.top.screen == .login && s.restoring)
    }

    /// Back from System Settings, Access is off checks again: still no access, it stays; with
    /// access, it goes on to the main menu.
    @Test func accessOffChecksAgainWhenClasifyComesBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) accessOffChecksAgainWhenClasifyComesBack") }

        var s = mainMenu()
        openSettings(&s)
        send(&s, .select, .menu)
        send(&s, .accessDenied(token: s.authAttempt))
        let token = s.authAttempt + 1
        #expect(send(&s, .activated) == [.restoreSession(token: token)])
        #expect(s.restoring && send(&s, .activated) == [])  // one check at a time
        send(&s, .accessDenied(token: token))
        #expect(s.stack == [Frame(screen: .accessOff)])
        #expect(!s.restoring)
        send(&s, .activated)
        send(&s, .restored(token: s.authAttempt, ok: true))
        #expect(s.stack == [Frame(screen: .main)] && s.signedIn)
    }

    /// A switch to Apple Music with no access ends on Access is off too, never on a dead end.
    @Test func aSwitchWithNoAccessShowsAccessOff() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSwitchWithNoAccessShowsAccessOff") }

        var s = mainMenu()
        openSettings(&s)
        send(&s, .select, .menu)
        send(&s, .accessDenied(token: s.authAttempt))
        #expect(s.stack == [Frame(screen: .accessOff)])
        #expect(!s.restoring && !s.signedIn)
    }

    /// Change 259: no subscription shows the Premium screen with Apple Music's words, and
    /// "Use Spotify" in place of "Log out".
    @Test func noSubscriptionOffersUseSpotify() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noSubscriptionOffersUseSpotify") }

        var s = mainMenu()
        openSettings(&s)
        send(&s, .select, .menu)
        send(&s, .notPremium(token: s.authAttempt))
        #expect(s.stack == [Frame(screen: .premium)])
        #expect(s.rows(for: s.top) == [.checkPremium, .getPremium, .useSpotify])
        #expect(send(&s, .wheel(2), .select).contains(.setService(.spotify)))
    }

    /// Change 263: Log out on Apple Music stops the music, clears the library and goes back
    /// to Pick Your Music, on Apple Music. Spotify there uses its stored login, if any.
    @Test func logOutOnAppleMusicGoesToPickYourMusic() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) logOutOnAppleMusicGoesToPickYourMusic") }

        var s = mainMenu()
        openSettings(&s)
        send(&s, .select, .menu)
        send(&s, .spotifyAppFound(true))  // the Spotify app is on this Mac
        send(&s, .restored(token: s.authAttempt, ok: true))
        openSettings(&s)
        s.top.sel = s.rows(for: s.top).firstIndex(of: .logOut) ?? -1
        #expect(send(&s, .select, .wheel(1), .select) == [.logOut])
        #expect(s.stack.count == 1 && s.top.screen == .pickMusic && s.top.sel == 1)
        #expect(!s.signedIn && s.library.isEmpty)
        let fx = send(&s, .wheel(-1), .select)
        #expect(fx == [.setService(.spotify), .restoreSession(token: s.authAttempt)])
        #expect(s.top.screen == .login && s.restoring)
    }

    /// CLA-103: Apple Music does not need the Spotify app. With no app, the Spotify App screen
    /// stays away on Apple Music, and Pick Your Music after a log out has Apple Music on top.
    @Test func withNoSpotifyAppAppleMusicGoesOnAndLogOutPutsAppleMusicFirst() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withNoSpotifyAppAppleMusicGoesOnAndLogOutPutsAppleMusicFirst") }

        var s = afterSetup()
        s.setupDone = false
        send(&s, .spotifyAppFound(false), .launch, .restored(token: 1, ok: false), .select, .select)
        #expect(send(&s, .select) == [.setService(.appleMusic), .logIn(token: 2)])
        send(&s, .spotifyAppFound(false), .authDone(token: 2, ok: true), now: 10)  // the app checks on the switch
        #expect(s.top.screen == .loggedIn)
        send(&s, .select)  // "You’re in" goes on: the first read, not the Spotify App screen
        #expect(s.top.screen == .yourMusic)

        var m = mainMenu()
        openSettings(&m)
        send(&m, .select, .menu)  // to Apple Music
        send(&m, .spotifyAppFound(false), .restored(token: m.authAttempt, ok: true))
        #expect(m.top.screen == .main && m.service == .appleMusic)  // no Spotify App screen
        openSettings(&m)
        m.top.sel = m.rows(for: m.top).firstIndex(of: .logOut) ?? -1
        #expect(send(&m, .select, .wheel(1), .select) == [.logOut])
        #expect(m.top.screen == .pickMusic && m.top.sel == 0)
        #expect(m.rows(for: m.top) == [.pickService(.appleMusic), .pickService(.spotify), .pickService(.local)])
    }

    /// `.libraryWords`: the texts follow the active service's library. A reset keeps them.
    @Test func libraryWordsSetTheTexts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) libraryWordsSetTheTexts") }

        var s = mainMenu()
        #expect(s.words == .spotify && s.likedSongsName == "Liked Songs")
        #expect(send(&s, .libraryWords(.appleMusic)) == [])
        #expect(s.words == .appleMusic && s.likedSongsName == "Favorite Songs")
        send(&s, .reset)
        #expect(s.words == .appleMusic)
    }
}

/// `ServiceLibrary` sends each call to the active service's library only.
@MainActor @Test func serviceLibraryUsesTheActiveService() async {
    let spotify = FakeLibrary(), apple = FakeLibrary()
    apple.words = .appleMusic
    let libraries = ServiceLibrary(spotify: spotify, appleMusic: apple, local: FakeLibrary(), service: .spotify)
    #expect(libraries.words == .spotify)
    _ = await libraries.restoreSession()
    libraries.service = .appleMusic
    #expect(libraries.words == .appleMusic)
    _ = await libraries.logIn(page: nil)
    libraries.logOut()
    _ = await libraries.playlists()
    _ = await libraries.artists()
    #expect(spotify.calls == ["restoreSession"] && spotify.fetches.isEmpty)
    #expect(apple.calls == ["logIn", "logOut"] && apple.fetches == ["playlists", "artists"])
    libraries.onProgress = { _, _, _, _ in }
    #expect(spotify.onProgress != nil && apple.onProgress != nil)
}

/// The store runs `.setService` before the login: the app sets the service, then the state
/// gets the new library's words, and the login goes to the new service.
@MainActor @Test func storeSetsTheServiceBeforeTheLogin() async {
    let spotify = FakeLibrary(), apple = FakeLibrary()
    apple.words = .appleMusic
    let libraries = ServiceLibrary(spotify: spotify, appleMusic: apple, local: FakeLibrary(), service: .spotify)
    let store = Store(player: FakePlayer(), library: libraries, state: mainMenu())
    store.onSetService = { service in libraries.service = service }
    store.send(.wheel(6))
    store.send(.select)  // Settings
    store.send(.select)  // Service: Apple Music
    store.send(.menu)
    #expect(libraries.service == .appleMusic && store.state.service == .appleMusic)
    #expect(store.state.words == .appleMusic && store.state.likedSongsName == "Favorite Songs")
    while apple.calls.isEmpty { await Task.yield() }
    // The words came in a nested send; the login after them still ran once, on Apple Music.
    #expect(apple.calls.filter { $0 == "restoreSession" }.count == 1 && spotify.calls.isEmpty)
}
