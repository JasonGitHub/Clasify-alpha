import Testing
@testable import ClasifyCore

/// CLA-202: the core knows its platform. The Mac keeps everything; the phone turns Mac things off.
@Suite struct PlatformTests {
    func on(_ platform: Platform, _ s: AppState) -> AppState {
        var s = s
        s.platform = platform
        return s
    }

    @Test func theMacIsTheDefaultAndHasEverything() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacIsTheDefaultAndHasEverything") }

        #expect(AppState().platform == .mac && AppState().features == Features(.mac))
        let f = Features(.mac)
        #expect(f.services == [.spotify, .appleMusic, .local] && f.serviceChoice)
        #expect(f.menuBar && f.views3D && !f.buttonVolumeBar && f.search)
        let phone = Features(.phone)
        #expect(phone.services == [.appleMusic] && !phone.serviceChoice)
        #expect(!phone.menuBar && !phone.views3D && phone.buttonVolumeBar && !phone.search)
        #expect(f.colorChoice && Features(.macStore).colorChoice && !phone.colorChoice)  // the phone is always black
        #expect(f.settingsLogOut && Features(.macStore).settingsLogOut && !phone.settingsLogOut)  // CLA-275
    }

    @Test func theMacKeepsTodaysRows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacKeepsTodaysRows") }

        var s = mainMenu()
        s.searchOn = true
        #expect(s.rows(for: Frame(screen: .settings))
            == [.service, .shuffle, .repeatMode, .deviceColor, .clicker, .menuBar, .about, .logOut])
        #expect(s.rows(for: Frame(screen: .main)).suffix(2) == [.search, .settings])
        s.hintsTrial = true
        #expect(s.tourSteps == [.tourPlay, .tourNext, .tourMenu, .tourTurn, .tourMenuBar])
    }

    @Test func thePhoneHasNoServiceMenuBarOrSearchRow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneHasNoServiceMenuBarOrSearchRow") }

        var s = on(.phone, mainMenu())
        s.searchOn = true
        // CLA-275: no Log out. CLA-373: the groups (Screen, Brightness, Screen On, Clicker and Audio Quality moved into them). CLA-365: Offline Mode after Repeat.
        #expect(s.rows(for: Frame(screen: .settings))
            == [.shuffle, .repeatMode, .offlineMode, .settingsGroup(.music), .settingsGroup(.screen), .settingsGroup(.wheel), .lockScreen, .about])
        #expect(s.rows(for: Frame(screen: .settingsGroup(.screen))) == [.screenGlass, .brightness, .keepScreenOn])
        #expect(s.rows(for: Frame(screen: .settingsGroup(.wheel))) == [.wheelColor, .clicker, .haptics])  // the Wheel row: Wheel › Color
        #expect(!s.rows(for: Frame(screen: .main)).contains(.search))
    }

    /// CLA-224: the phone's "Lock Screen" row, after Clicker, turns the lock screen card on and off.
    /// It is saved, Off by default since CLA-357. The Mac and the store app have no such row.
    @Test func thePhoneHasALockScreenRowThatTurnsTheCardOn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneHasALockScreenRowThatTurnsTheCardOn") }

        var s = on(.phone, mainMenu())
        #expect(s.features.lockScreen && !s.lockScreen)  // CLA-357: was On
        #expect(!Features(.mac).lockScreen && !Features(.macStore).lockScreen)
        #expect(!mainMenu().rows(for: Frame(screen: .settings)).contains(.lockScreen))
        s.stack.append(Frame(screen: .settings))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .lockScreen) ?? -1
        send(&s, .select)
        #expect(s.lockScreen && s.top.screen == .settings)
        #expect(s.settings.lockScreen)
        send(&s, .select)
        #expect(!s.lockScreen && !s.settings.lockScreen)
        let saved = FakeSettings()
        saved.values = ["settings.lockScreen": "true"]
        #expect(Settings(from: saved).lockScreen && !Settings(from: FakeSettings()).lockScreen)  // CLA-357: was On
    }

    /// CLA-357 (Jason 12:01 JST 12-17, "Off by default"): a fresh install starts with the lock
    /// screen card Off. A saved value stays: people who have the app have "true" saved (every
    /// settings change, and the daily use about once a minute, writes all settings), so they keep it.
    @MainActor @Test func theLockScreenCardIsOffByDefaultAndASavedValueStays() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLockScreenCardIsOffByDefaultAndASavedValueStays") }

        #expect(!AppState().lockScreen && !Settings().lockScreen)
        let fresh = FakeSettings()
        #expect(!Settings(from: fresh).lockScreen)
        let kept = FakeSettings()
        kept.values = ["settings.lockScreen": "true"]
        #expect(Settings(from: kept).lockScreen)
        let off = FakeSettings()
        off.values = ["settings.lockScreen": "false"]
        #expect(!Settings(from: off).lockScreen)
        // The Store loads a saved "true" over the new default; a fresh install starts Off.
        let env = Dependencies(now: { 0 }, random: { _ in 0 })
        #expect(Store(player: FakePlayer(), library: FakeLibrary(), state: mainMenu(), env: env, settings: kept, platform: .phone).state.lockScreen)
        #expect(!Store(player: FakePlayer(), library: FakeLibrary(), state: mainMenu(), env: env, settings: FakeSettings(), platform: .phone).state.lockScreen)
        // The row turns it On, and that is saved (the Store saves the settings on each change).
        var s = on(.phone, mainMenu())
        s.stack.append(Frame(screen: .settings))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .lockScreen) ?? -1
        send(&s, .select)
        let saved = FakeSettings()
        s.settings.save(to: saved)
        #expect(s.lockScreen && saved.values["settings.lockScreen"] == "true")
    }

    @Test func thePhoneSettingsHaveNoColorRowAndTheWheelSkipsNone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneSettingsHaveNoColorRowAndTheWheelSkipsNone") }

        var s = on(.phone, mainMenu())
        s.top.sel = s.rows(for: s.top).firstIndex(of: .settings) ?? -1
        send(&s, .select)
        #expect(s.top.screen == .settings)
        let color = s.color, clicker = s.clicker
        send(&s, .wheel(2))  // Shuffle, Repeat, then Offline Mode (CLA-365)
        #expect(s.rows(for: s.top)[s.top.sel] == .offlineMode)
        send(&s, .wheel(2), now: 100.5)  // Music, then Screen (CLA-373: the group, where Color was)
        #expect(s.rows(for: s.top)[s.top.sel] == .settingsGroup(.screen))
        send(&s, .select, now: 101)
        #expect(s.top.screen == .settingsGroup(.screen) && s.rows(for: s.top)[s.top.sel] == .screenGlass)
        send(&s, .wheel(1), now: 101.5)  // then Brightness (CLA-360)
        #expect(s.rows(for: s.top)[s.top.sel] == .brightness)
        send(&s, .wheel(1), now: 102)  // then Keep Screen On (CLA-226)
        #expect(s.rows(for: s.top)[s.top.sel] == .keepScreenOn)
        send(&s, .menu, now: 102.5)
        send(&s, .wheel(1), now: 103)  // then Wheel, and its Clicker
        #expect(s.rows(for: s.top)[s.top.sel] == .settingsGroup(.wheel))
        send(&s, .select, now: 103.5)
        #expect(s.rows(for: s.top)[s.top.sel] == .wheelColor)  // Wheel › Color first
        send(&s, .wheel(1), now: 103.75)
        #expect(s.rows(for: s.top)[s.top.sel] == .clicker)
        send(&s, .select)
        #expect(s.clicker != clicker && s.color == color)
        send(&s, .menu, now: 104)
        send(&s, .wheel(40), now: 105)
        #expect(s.rows(for: s.top)[s.top.sel] == .about)  // the last row: CLA-275, no Log out
        var store = on(.macStore, mainMenu())
        store.service = .appleMusic
        #expect(store.rows(for: Frame(screen: .settings)).contains(.deviceColor))
    }

    @Test func thePhoneTourHasNoTurnOrMenuBarStep() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneTourHasNoTurnOrMenuBarStep") }

        var s = on(.phone, mainMenu())
        s.hintsTrial = true
        #expect(s.tourSteps == [.tourPlay, .tourNext, .tourMenu])
    }

    @Test func theMacMenuBarClick3DAndVolumeWorkAsToday() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacMenuBarClick3DAndVolumeWorkAsToday") }

        var s = mainMenu()
        #expect(send(&s, .menuBarClick(shown: true)) == [.hideWindow])
        send(&s, .deviceTurned(true))
        #expect(s.deviceTurned)
        send(&s, .deviceTurned(false), .view3D(.turn, open: true))
        #expect(s.viewOpen[.turn] != nil)
    }

    @Test func thePhoneIgnoresMenuBarClicksAnd3D() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneIgnoresMenuBarClicksAnd3D") }

        var s = on(.phone, mainMenu())
        let before = s
        #expect(send(&s, .menuBarClick(shown: true), .menuBarClick(shown: false)).isEmpty)
        #expect(send(&s, .deviceTurned(true), .view3D(.turn, open: true), .view3D(.apart, open: true)).isEmpty)
        #expect(s == before && !s.deviceTurned && s.viewOpen.isEmpty && s.today == nil)
    }

    /// Jason 14:40 JST 12-12: the phone's wheel sets the volume as the Mac's does, and the
    /// side buttons' changes come back as `.volumeReported`.
    @Test func thePhoneWheelOnNowPlayingSetsTheVolumeAsOnTheMac() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneWheelOnNowPlayingSetsTheVolumeAsOnTheMac") }

        var mac = playing()
        send(&mac, .menu, .wheel(-1), .select)  // Now Playing
        #expect(mac.top.screen == .now && send(&mac, .wheel(-2)) == [.setVolume(50)])
        var s = on(.phone, playing())
        s.service = .appleMusic  // the phone's one service; `playing()` is a Spotify state
        send(&s, .menu, .wheel(-1), .select)
        #expect(s.top.screen == .now && send(&s, .wheel(-2)) == [.setVolume(50)] && s.volume == 50)
        send(&s, .volumeReported(31))
        #expect(s.volume == 31)
    }

    /// Jason 15:18 JST 12-12: on the phone's Now Playing, a side-button change shows the volume
    /// bar with the wheel's timeout. A known value (our own write's echo) opens nothing.
    func phoneNowPlaying() -> AppState {
        var s = on(.phone, playing())
        s.service = .appleMusic  // the phone's one service; `playing()` is a Spotify state
        return s
    }

    @Test func aSideButtonChangeOnNowPlayingShowsTheVolumeBar() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSideButtonChangeOnNowPlayingShowsTheVolumeBar") }

        var s = phoneNowPlaying()
        #expect(s.top.screen == .now && s.nowMode == .volume && s.overlayUntil == 0)
        #expect(send(&s, .volumeReported(s.volume - 10), now: 200).isEmpty)
        #expect(s.overlayUntil == 201.5 && s.nowMode == .volume)
        send(&s, .tick, now: 202)
        #expect(s.overlayUntil == 0)  // it hides as after a wheel turn
    }

    @Test func theSameVolumeOpensNoBar() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSameVolumeOpensNoBar") }

        var s = phoneNowPlaying()
        send(&s, .volumeReported(s.volume))
        #expect(s.overlayUntil == 0)
        send(&s, .wheel(-2), now: 300)  // our own write, then its echo
        let open = s.overlayUntil
        send(&s, .volumeReported(s.volume), now: 301)
        #expect(open == 301.5 && s.overlayUntil == open)
    }

    @Test func aSideButtonChangeElsewhereOrOverASliderOpensNoBar() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSideButtonChangeElsewhereOrOverASliderOpensNoBar") }

        var s = phoneNowPlaying()
        send(&s, .menu)
        #expect(s.top.screen != .now)
        send(&s, .volumeReported(s.volume - 10))
        #expect(s.overlayUntil == 0 && s.volume == phoneNowPlaying().volume - 10)
        var slider = phoneNowPlaying()
        send(&slider, .select, now: 400)  // the scrub bar
        let until = slider.overlayUntil
        send(&slider, .volumeReported(slider.volume - 10), now: 401)
        #expect(slider.nowMode == .scrub && slider.overlayUntil == until)
    }

    @Test func theMacShowsNoBarForAReportedVolume() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacShowsNoBarForAReportedVolume") }

        for platform in [Platform.mac, .macStore] {
            var s = on(platform, playing())
            s.service = .appleMusic
            send(&s, .volumeReported(s.volume - 10))
            #expect(s.overlayUntil == 0)
        }
    }

    @Test func aSpotifyReportStaysUntouched() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSpotifyReportStaysUntouched") }

        var s = on(.phone, playing())  // a Spotify state
        let before = s
        send(&s, .volumeReported(before.volume - 10))
        #expect(s.volume == before.volume && s.overlayUntil == 0)
    }

    @Test func aResetAndTheSettingsKeepThePlatform() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aResetAndTheSettingsKeepThePlatform") }

        var s = on(.phone, mainMenu())
        s.settings = AppState().settings
        #expect(s.platform == .phone)
        send(&s, .reset)
        #expect(s.platform == .phone)
    }

    @MainActor @Test func theStoreTakesThePlatform() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreTakesThePlatform") }

        #expect(Store(player: FakePlayer(), library: FakeLibrary()).state.platform == .mac)
        #expect(Store(player: FakePlayer(), library: FakeLibrary(), platform: .phone).state.platform == .phone)
    }

    /// Flow glide 120, 60 Hz fault (build 140): the strip moves on the clock only above 60 Hz.
    @Test func theStripMovesOnTheClockOnlyAbove60Hz() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStripMovesOnTheClockOnlyAbove60Hz") }

        #expect(Features.stripOnClock(screenMax: 120, lowPower: false))
        #expect(!Features.stripOnClock(screenMax: 120, lowPower: true))  // Low Power Mode holds 60
        #expect(!Features.stripOnClock(screenMax: 60, lowPower: false))  // no ProMotion
        #expect(!Features.stripOnClock(screenMax: 0, lowPower: false))  // unknown: as on 139
        #expect(Features.stripOnClock(screenMax: 120, lowPower: false, period: 1.0 / 120))
        #expect(!Features.stripOnClock(screenMax: 120, lowPower: false, period: 1.0 / 60))  // heat holds 60
    }
}
