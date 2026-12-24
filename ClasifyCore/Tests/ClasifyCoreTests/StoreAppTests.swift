import Testing
@testable import ClasifyCore

/// The Mac App Store version (CTO 14:47 JST 12-09): `Platform.macStore` is the Mac app with Apple
/// Music and On This Mac only. No Spotify, no activation server, no beta notices; Report a
/// Problem opens a mail, as on the phone.
@Suite struct StoreAppTests {
    func onStore(_ s: AppState) -> AppState {
        var s = s
        s.platform = .macStore
        return s
    }

    @Test func theStoreAppHasAppleMusicAndOnThisMacAndTheMacParts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreAppHasAppleMusicAndOnThisMacAndTheMacParts") }

        let f = Features(.macStore)
        #expect(f.services == [.appleMusic, .local] && f.serviceChoice)
        #expect(f.menuBar && f.views3D && !f.buttonVolumeBar && f.search)
        #expect(!f.activation && !f.betaNotices && f.mailReport)
        let mac = Features(.mac)
        #expect(mac.activation && mac.betaNotices && !mac.mailReport)
    }

    @Test func theServiceRowSkipsSpotify() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theServiceRowSkipsSpotify") }

        let store = Features(.macStore), mac = Features(.mac), phone = Features(.phone)
        #expect(store.service(after: .appleMusic) == .local && store.service(after: .local) == .appleMusic)
        #expect(store.service(after: .spotify) == .appleMusic)
        #expect(mac.service(after: .local) == .spotify && mac.service(after: .spotify) == .appleMusic)
        #expect(phone.service(after: .appleMusic) == .appleMusic)
        var s = onStore(mainMenu())
        s.service = .appleMusic
        send(&s, .wheel(99), .select)  // Settings
        #expect(s.top.screen == .settings && s.rows(for: s.top).first == .service)
        send(&s, .wheel(-99), .select)
        #expect(s.pendingService == .local)
        send(&s, .select)
        #expect(s.pendingService == .appleMusic)
    }

    @Test func pickYourMusicHasNoSpotifyRow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) pickYourMusicHasNoSpotifyRow") }

        var s = AppState(platform: .macStore)
        send(&s, .launch, .restored(token: 1, ok: false), .select, .select)  // Hello, Color
        #expect(s.top.screen == .pickMusic)
        #expect(s.rows(for: s.top) == [.pickService(.appleMusic), .pickService(.local)] && s.top.sel == 0)
        #expect(AppState().rows(for: Frame(screen: .pickMusic)).contains(.pickService(.spotify)))  // the Mac keeps it
    }

    @Test func noUseSpotifyRowAndNoActivate() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noUseSpotifyRowAndNoActivate") }

        var s = AppState(platform: .macStore)
        s.service = .appleMusic
        #expect(s.rows(for: Frame(screen: .accessOff)) == [.openPrivacy, .pickYourMusic])
        #expect(s.rows(for: Frame(screen: .premium)) == [.checkPremium, .getPremium, .pickYourMusic])
        #expect(!s.activateGated && s.freeCounts)  // no Activate; the free songs count (StoreKit pays)
        #expect(AppState().rows(for: Frame(screen: .accessOff)) == [.openPrivacy, .useSpotify])
    }

    @Test func theSettingsHaveNoSignInRowAndAboutReportsByMail() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSettingsHaveNoSignInRowAndAboutReportsByMail") }

        var s = onStore(mainMenu())
        s.service = .appleMusic
        #expect(s.rows(for: Frame(screen: .settings))
            == [.service, .shuffle, .repeatMode, .deviceColor, .clicker, .menuBar, .about, .logOut])
        #expect(s.aboutStatusOpens)
    }

    /// Codex on #634: denied Apple Music access is no dead end; "Pick Your Music" goes back to the pick.
    @Test func deniedAccessCanPickOnThisMac() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) deniedAccessCanPickOnThisMac") }

        var s = AppState(platform: .macStore)
        send(&s, .launch, .restored(token: 1, ok: false), .select, .select)  // Pick Your Music
        send(&s, .select)  // Apple Music: its login starts
        send(&s, .accessDenied(token: s.top.token))
        #expect(s.top.screen == .accessOff)
        send(&s, .wheel(1), .select)
        #expect(s.top.screen == .pickMusic && s.rows(for: s.top).count == 2)
    }

    @MainActor @Test func aSavedSpotifyServiceReadsAsAppleMusic() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSavedSpotifyServiceReadsAsAppleMusic") }

        let saved = FakeSettings()
        saved.values = ["settings.service": MusicService.spotify.rawValue]
        let store = Store(player: FakePlayer(), library: FakeLibrary(), settings: saved, platform: .macStore)
        #expect(store.state.platform == .macStore && store.state.service == .appleMusic)
    }
}
