import Testing
@testable import ClasifyCore

/// CLA-373 (Jason "Perfect. I like this one. Go build this." 03:40 JST 12-18, Designer 2's spec
/// settings-groups-build-spec.md): the iPhone's Settings in groups. The top list: Shuffle,
/// Repeat, Music ›, Screen ›, Wheel ›, Lock Screen, About. A group row opens its list with the
/// first row selected; MENU comes back with the group row selected. A group with no row to show
/// is hidden. The saved settings and their keys do not change. The Mac keeps its flat list.
@Suite struct SettingsGroupsTests {
    /// The phone's Settings, Apple Music words, catalog songs playable.
    func phoneSettings() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        send(&s, .libraryWords(.appleMusic))
        s.catalogPlays = true
        s.stack.append(Frame(screen: .settings))
        return s
    }

    @Test func onlyThePhoneHasGroups() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasGroups") }

        #expect(Features(.phone).settingsGroups && !Features(.mac).settingsGroups && !Features(.macStore).settingsGroups)
        let s = phoneSettings()
        #expect(s.rows(for: s.top)
            == [.shuffle, .repeatMode, .offlineMode, .settingsGroup(.music), .settingsGroup(.screen), .settingsGroup(.wheel), .lockScreen, .about])
        // The Mac with the same words: today's flat list, no group row.
        var mac = s
        mac.platform = .mac
        #expect(!mac.rows(for: mac.top).contains { if case .settingsGroup = $0 { true } else { false } })
        #expect(mac.rows(for: mac.top).contains(.clicker))
    }

    @Test func eachGroupHoldsItsRowsInTheSpecOrder() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eachGroupHoldsItsRowsInTheSpecOrder") }

        let s = phoneSettings()
        #expect(s.rows(for: Frame(screen: .settingsGroup(.music))) == [.songsScope, .artistShows, .coverFlowShows, .audioQuality])
        #expect(s.rows(for: Frame(screen: .settingsGroup(.screen))) == [.screenGlass, .brightness, .keepScreenOn])
        #expect(s.rows(for: Frame(screen: .settingsGroup(.wheel))) == [.wheelColor, .clicker, .haptics])  // Wheel › Color
        #expect(SettingsGroup.allCases.allSatisfy { Screen.settingsGroup($0).isList })
    }

    /// Each group row opens its list with the first row selected; MENU comes back to the same
    /// group row, and the top list's other rows stay where they were.
    @Test(arguments: SettingsGroup.allCases)
    func aGroupOpensAtItsFirstRowAndMenuComesBack(_ group: SettingsGroup) {
        var s = phoneSettings()
        let at = s.rows(for: s.top).firstIndex(of: .settingsGroup(group)) ?? -1
        s.top.sel = at
        send(&s, .select)
        #expect(s.top.screen == .settingsGroup(group) && s.top.sel == 0)
        #expect(s.stack.map(\.screen) == [.main, .settings, .settingsGroup(group)])
        send(&s, .menu)
        #expect(s.top.screen == .settings && s.top.sel == at)
    }

    /// A row inside a group changes its setting and stays on the group's list.
    @Test func aRowInAGroupChangesItsSettingInPlace() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRowInAGroupChangesItsSettingInPlace") }

        var s = phoneSettings()
        s.stack.append(Frame(screen: .settingsGroup(.wheel)))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .clicker) ?? -1  // after Color
        let clicker = s.clicker
        send(&s, .select)
        #expect(s.clicker != clicker && s.top.screen == .settingsGroup(.wheel))
    }

    /// Brightness opens from the Screen group and MENU comes back to it, on the Brightness row.
    @Test func brightnessComesBackToTheScreenGroup() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) brightnessComesBackToTheScreenGroup") }

        var s = phoneSettings()
        s.top.sel = s.rows(for: s.top).firstIndex(of: .settingsGroup(.screen)) ?? -1
        send(&s, .select)  // opens Screen, as a press on its row does
        s.top.sel = s.rows(for: s.top).firstIndex(of: .brightness) ?? -1
        send(&s, .select)
        #expect(s.top.screen == .brightness)
        send(&s, .menu)
        #expect(s.top.screen == .settingsGroup(.screen) && s.rows(for: s.top)[s.top.sel] == .brightness)
        send(&s, .menu)
        #expect(s.top.screen == .settings && s.rows(for: s.top)[s.top.sel] == .settingsGroup(.screen))
    }

    /// The Music group follows the service's words: with Spotify's words only Audio Quality is
    /// left, and the group still shows. (No phone today has a group with no row; the top list
    /// hides one if a later switch empties it.)
    @Test func theMusicGroupFollowsTheWords() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMusicGroupFollowsTheWords") }

        var s = phoneSettings()
        send(&s, .libraryWords(.spotify))
        #expect(s.rows(for: Frame(screen: .settingsGroup(.music))) == [.audioQuality])
        #expect(s.rows(for: Frame(screen: .settings)).contains(.settingsGroup(.music)))
        s.catalogPlays = false
        send(&s, .libraryWords(.appleMusic))
        #expect(s.rows(for: Frame(screen: .settingsGroup(.music))) == [.songsScope, .coverFlowShows, .audioQuality])
    }

    /// The groups change only where the rows show: every setting keeps its key and value.
    @Test func savedSettingsKeepTheirKeys() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) savedSettingsKeepTheirKeys") }

        let store = FakeSettings()
        var old = Settings()
        old.clicker = false
        old.brightness = 45
        old.keepScreenOn = true
        old.screenGlass = .white
        old.save(to: store)
        let keys = Set(store.values.keys)
        #expect(keys.isSuperset(of: ["settings.brightness", "settings.keepScreenOn", "settings.screenGlass"]))
        #expect(!keys.contains { $0.lowercased().contains("group") })  // no new key
        var s = phoneSettings()
        s.settings = Settings(from: store)
        #expect(!s.clicker && s.brightness == 45 && s.keepScreenOn && s.screenGlass == .white)
    }
}
