import Testing
@testable import ClasifyCore

/// The iPhone's Dark Mode setting (Designer 3's dark-mode-build-spec.md, Jason's build OK 20:59 JST
/// 12-26): Settings › Screen › Dark Mode, Auto, On or Off, in the Color row's place. Everyone
/// starts on Auto. Behind `Features.darkMode`, off until its screens are drawn.
@Suite struct DarkModeTests {
    func phone(on: Bool = true) -> AppState {
        var s = mainMenu()
        s.platform = .phone
        s.darkModeTest = on
        return s
    }

    func rows(_ s: AppState) -> [Row] { s.rows(for: Frame(screen: .settingsGroup(.screen))) }

    @Test func itIsOffForEveryoneForNow() {
        for platform in [Platform.phone, .mac, .macStore] { #expect(!Features(platform).darkMode) }
        var s = phone(on: false)
        #expect(rows(s) == [.screenGlass, .brightness, .keepScreenOn])
        // Off: the Color setting decides, whatever the iPhone's look and a saved Dark Mode say.
        s.darkMode = .on
        s.screenGlass = .white
        #expect(s.screenLook(systemDark: true) == .white)
        s.screenGlass = .blue
        #expect(s.screenLook(systemDark: true) == .blue)
    }

    @Test func darkModeIsTheFirstScreenRowAndColorIsGone() {
        #expect(rows(phone()) == [.darkMode, .brightness, .keepScreenOn])
    }

    @Test func centerGoesAutoOnOffAndBack() {
        var s = phone()
        s.stack += [Frame(screen: .settings), Frame(screen: .settingsGroup(.screen))]
        #expect(s.rows(for: s.top)[s.top.sel] == .darkMode && s.darkMode == .auto)
        for next in [DarkMode.on, .off, .auto] {
            send(&s, .select)
            #expect(s.darkMode == next && s.settings.darkMode == next)
            #expect(s.top.screen == .settingsGroup(.screen) && s.top.sel == 0)
        }
    }

    @Test func autoFollowsTheIPhoneAndOnAndOffDoNot() {
        var s = phone()
        #expect(s.screenLook(systemDark: true) == .dark && s.screenLook(systemDark: false) == .white)
        s.darkMode = .on
        #expect(s.screenLook(systemDark: true) == .dark && s.screenLook(systemDark: false) == .dark)
        s.darkMode = .off
        #expect(s.screenLook(systemDark: true) == .white && s.screenLook(systemDark: false) == .white)
    }

    @Test func theFirstRunStaysWhiteUntilItsScreensFade() {
        var s = phone()
        s.darkMode = .on
        s.setupDone = false
        #expect(s.screenLook(systemDark: true) == .white)
        s.firstRunBox.value.exited = true  // its own screens are gone; setup is not done yet
        #expect(s.screenLook(systemDark: true) == .dark)
        s.stack = [Frame(screen: .hello)]
        #expect(s.screenLook(systemDark: true) == .white)
    }

    @Test func systemLookKeepsTheIPhonesLookInMemoryOnly() {
        var s = phone()
        let saved = s.settings
        send(&s, .systemLook(dark: true))
        #expect(s.systemDark && s.settings == saved && s.darkMode == .auto)
        send(&s, .reset)
        #expect(s.systemDark && s.features.darkMode)  // a reset does not change the iPhone
        send(&s, .systemLook(dark: false))
        #expect(!s.systemDark)
        #expect(!Action.systemLook(dark: true).isUserInput)
        var mac = mainMenu()
        send(&mac, .systemLook(dark: true))
        #expect(!mac.systemDark)
    }

    /// Leaving the front, iOS draws the app in both looks for the app switcher: the card must not
    /// take that. Back in front, the app sends the look again.
    @Test func theCardTakesTheIPhonesLookOnlyInFront() {
        var s = phone()
        #expect(s.cardLook == .white)
        send(&s, .appInactive, .systemLook(dark: true))
        #expect(!s.systemDark && s.cardLook == .white)
        send(&s, .appActive, .systemLook(dark: true))
        #expect(s.systemDark && s.cardLook == .dark)
        send(&s, .appInactive, .systemLook(dark: false))
        #expect(s.cardLook == .dark)
        s.darkMode = .off  // On and Off are always right
        #expect(s.cardLook == .white)
    }

    @Test(arguments: ["Blue", "White", nil])
    func everyoneStartsOnAuto(old: String?) {
        let store = FakeSettings()
        store.values["settings.screenGlass"] = old
        store.values["setup.done"] = "true"
        var s = phone()
        s.settings = Settings(from: store)
        #expect(s.darkMode == .auto)
        #expect(s.screenLook(systemDark: true) == .dark && s.screenLook(systemDark: false) == .white)
        s.settings.save(to: store)
        #expect(store.values["settings.darkMode"] == nil && store.values["settings.screenGlass"] == nil)
    }

    @Test func onAndOffAreSavedAndAutoRemovesTheKey() {
        let store = FakeSettings()
        var s = phone()
        for (mode, value) in [(DarkMode.on, "On"), (.off, "Off"), (.auto, nil)] as [(DarkMode, String?)] {
            s.darkMode = mode
            s.settings.save(to: store)
            #expect(store.values["settings.darkMode"] == value)
            #expect(Settings(from: store).darkMode == mode)
        }
        store.values["settings.darkMode"] = "Pink"
        #expect(Settings(from: store).darkMode == .auto)  // an unknown value
    }

    @MainActor @Test func theOldColorIsRemovedAtLaunchOnlyWithDarkMode() {
        func launch(_ platform: Platform, on: Bool) -> FakeSettings {
            let store = FakeSettings()
            store.values["settings.screenGlass"] = "Blue"
            var s = AppState()
            s.darkModeTest = on
            _ = Store(player: FakePlayer(), library: FakeLibrary(), state: s, settings: store, platform: platform)
            return store
        }
        #expect(launch(.phone, on: true).values["settings.screenGlass"] == nil)
        #expect(launch(.phone, on: false).values["settings.screenGlass"] == "Blue")
        #expect(launch(.mac, on: true).values["settings.screenGlass"] == "Blue")
    }

    @Test func theMacStaysBlueAndSavesNothing() {
        let store = FakeSettings()
        store.values["settings.darkMode"] = "On"  // not written by a Mac, but even so
        var mac = mainMenu()
        mac.darkModeTest = true
        mac.settings = Settings(from: store)
        #expect(mac.darkMode == .auto && !mac.features.darkMode)
        #expect(mac.screenLook(systemDark: true) == .blue)
        let empty = FakeSettings()
        mac.settings.save(to: empty)
        #expect(empty.values["settings.darkMode"] == nil && empty.values["settings.screenGlass"] == nil)
    }
}
