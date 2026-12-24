import Testing
@testable import ClasifyCore

/// Jason 👍 00:48 JST 12-19 (Designer 3's haptics-test-build-spec.md, a test build): the iPhone's
/// Settings › Wheel gets "Haptics" Off / Light / Medium / Strong, after Clicker. Light is today's
/// feel (Jason 00:50 JST). Clicker now turns only the click sound. No migration (Jason 00:49 JST):
/// everyone starts at Light, and a saved Clicker keeps its value. The Mac has no such row and saves nothing.
@Suite struct HapticsSettingTests {
    func phone() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        return s
    }

    @Test func onlyThePhoneHasTheRowLastInTheWheelGroup() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasTheRowLastInTheWheelGroup") }

        #expect(Features(.phone).haptics && !Features(.mac).haptics && !Features(.macStore).haptics)
        #expect(phone().rows(for: Frame(screen: .settingsGroup(.wheel))) == [.wheelColor, .clicker, .haptics])
        #expect(!phone().rows(for: Frame(screen: .settings)).contains(.haptics))
        #expect(!mainMenu().rows(for: Frame(screen: .settings)).contains(.haptics))
    }

    @Test func centerGoesMediumStrongOffAndBackToLight() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) centerGoesMediumStrongOffAndBackToLight") }

        var s = phone()
        #expect(s.haptics == .light)
        s.stack.append(Frame(screen: .settingsGroup(.wheel)))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .haptics) ?? -1
        let clicker = s.clicker
        var seen: [HapticsLevel] = []
        for _ in 0..<4 {
            send(&s, .select)
            seen.append(s.haptics)
            #expect(s.top.screen == .settingsGroup(.wheel) && s.settings.haptics == s.haptics)
        }
        #expect(seen == [.medium, .strong, .off, .light])
        #expect(s.clicker == clicker)  // the sound setting does not move
        #expect(HapticsLevel.allCases.map(\.rawValue) == ["Off", "Light", "Medium", "Strong"])
    }

    @Test func clickerChangesOnlyTheSound() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) clickerChangesOnlyTheSound") }

        var s = phone()
        s.stack.append(Frame(screen: .settingsGroup(.wheel)))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .clicker) ?? -1
        send(&s, .select)
        #expect(!s.clicker && s.haptics == .light)
        #expect(HapticFeel.feel(.tick, at: s.haptics) != nil)  // the taps stay
    }

    @Test func aLevelIsSavedAndLightRemovesTheKey() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLevelIsSavedAndLightRemovesTheKey") }

        let store = FakeSettings()
        var saved = Settings()
        saved.haptics = .strong
        saved.save(to: store)
        #expect(store.values["settings.haptics"] == "Strong")
        #expect(Settings(from: store).haptics == .strong)
        var s = phone()
        s.settings = Settings(from: store)
        #expect(s.haptics == .strong)
        saved.haptics = .light
        saved.save(to: store)
        #expect(store.values["settings.haptics"] == nil)
    }

    /// No migration: a saved Clicker Off still starts at Light, and keeps its value.
    @Test func noKeyIsLightEvenWithClickerOff() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noKeyIsLightEvenWithClickerOff") }

        let store = FakeSettings()
        #expect(Settings(from: store).haptics == .light)
        store.values["settings.clicker"] = "false"
        let read = Settings(from: store)
        #expect(read.haptics == .light && !read.clicker)
        store.values["settings.haptics"] = "Loud"
        #expect(Settings(from: store).haptics == .light)
    }

    @Test func theMacStaysLightAndSavesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacStaysLightAndSavesNothing") }

        let store = FakeSettings()
        store.values["settings.haptics"] = "Off"
        var mac = mainMenu()
        mac.settings = Settings(from: store)
        #expect(mac.haptics == .light && mac.settings.haptics == .light)
        let written = FakeSettings()
        mac.settings.save(to: written)
        #expect(written.values["settings.haptics"] == nil)
    }

    /// Light is today's taps, call for call (PhoneHaptics before this change): the selection
    /// tick, the medium press with no intensity, the lift at 0.5, the light icon tap with no intensity.
    @Test func lightIsTodaysFeel() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) lightIsTodaysFeel") }

        #expect(HapticFeel.feel(.tick, at: .light) == .selection)
        #expect(HapticFeel.feel(.press, at: .light) == .impact(.medium, nil))
        #expect(HapticFeel.feel(.lift, at: .light) == .impact(.medium, 0.5))
        #expect(HapticFeel.feel(.icon, at: .light) == .impact(.light, nil))
    }

    @Test func mediumAndStrongAreTheSpecsTable() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) mediumAndStrongAreTheSpecsTable") }

        #expect(HapticFeel.feel(.tick, at: .medium) == .impact(.rigid, 0.6))
        #expect(HapticFeel.feel(.press, at: .medium) == .impact(.heavy, 1.0))
        #expect(HapticFeel.feel(.lift, at: .medium) == .impact(.heavy, 0.5))
        #expect(HapticFeel.feel(.icon, at: .medium) == .impact(.medium, 0.8))
        #expect(HapticFeel.feel(.tick, at: .strong) == .impact(.rigid, 1.0))
        #expect(HapticFeel.feel(.press, at: .strong) == .impact(.heavy, 1.0))
        #expect(HapticFeel.feel(.lift, at: .strong) == .impact(.heavy, 0.65))
        #expect(HapticFeel.feel(.icon, at: .strong) == .impact(.medium, 1.0))
    }

    @Test func offHasNoTaps() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offHasNoTaps") }

        for event in HapticFeel.Event.allCases { #expect(HapticFeel.feel(event, at: .off) == nil) }
    }

    /// #1228 sound checks: the tap the iPhone plays for a skin's input before the store
    /// (`PhoneModel.send`), upright: presses and Now Playing's cover tap, the light icon tap for
    /// shuffle and repeat. The album screen's presses: `InnerFlowSoundTests`.
    @Test func theTapBeforeTheStoreIsAPressOrAnIconTap() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTapBeforeTheStoreIsAPressOrAnIconTap") }

        let s = phone()
        #expect(!s.innerShows)
        for press: Action in [.select, .menu, .play, .next, .prev, .nowCoverTap] {
            #expect(HapticFeel.inputEvent(press, in: s, at: 100) == .press, "\(press)")
        }
        #expect(HapticFeel.inputEvent(.toggleShuffle, in: s, at: 100) == .icon && HapticFeel.inputEvent(.cycleRepeat, in: s, at: 100) == .icon)
        let none: [Action] = [.wheel(1), .holdHome, .holdCenter, .flowDrag(travel: 1), .flowLift(velocity: 0),
                              .flowTap(index: 0), .flowTap(index: 2), .transport(.playPause)]
        for action in none { #expect(HapticFeel.inputEvent(action, in: s, at: 100) == nil, "\(action)") }
    }
}
