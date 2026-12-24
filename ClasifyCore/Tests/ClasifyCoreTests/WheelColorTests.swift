import Testing
@testable import ClasifyCore

/// Jason "Go with A and build" 03:31 JST 12-18 (Designer 2's wheel-color-build-spec.md): the
/// iPhone's Settings row Wheel › Color (CLA-373: the Wheel group's first row) picks the click
/// wheel's color. Center goes to the next of 7 colors, then back to Black. Saved; no key = Black, so
/// existing installs see today's wheel. The Mac and the store app have no such row and save nothing.
@Suite struct WheelColorTests {
    func phone() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        return s
    }

    @Test func onlyThePhoneHasTheRowFirstInTheWheelGroup() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasTheRowFirstInTheWheelGroup") }

        #expect(Features(.phone).wheelColor && !Features(.mac).wheelColor && !Features(.macStore).wheelColor)
        #expect(phone().rows(for: Frame(screen: .settingsGroup(.wheel))) == [.wheelColor, .clicker, .haptics])  // CLA-373
        #expect(!phone().rows(for: Frame(screen: .settings)).contains(.wheelColor))  // not in the top list
        #expect(!mainMenu().rows(for: Frame(screen: .settings)).contains(.wheelColor))
        var store = mainMenu()
        store.platform = .macStore
        #expect(!store.rows(for: Frame(screen: .settings)).contains(.wheelColor))
    }

    @Test func centerGoesThroughTheSevenColorsInOrderAndBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) centerGoesThroughTheSevenColorsInOrderAndBack") }

        var s = phone()
        #expect(s.wheelColor == .black)
        s.stack.append(Frame(screen: .settings))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .settingsGroup(.wheel)) ?? -1
        send(&s, .select)  // CLA-373: Wheel opens on Color
        #expect(s.top.screen == .settingsGroup(.wheel) && s.rows(for: s.top)[s.top.sel] == .wheelColor)
        var seen: [WheelColor] = []
        for _ in 0..<7 {
            send(&s, .select)
            seen.append(s.wheelColor)
            #expect(s.top.screen == .settingsGroup(.wheel) && s.settings.wheelColor == s.wheelColor)
        }
        #expect(seen == [.silver, .red, .burgundy, .midnight, .deepBlue, .cosmicOrange, .black])
        #expect(WheelColor.allCases.map(\.rawValue) == ["Black", "Silver", "Red", "Burgundy", "Midnight", "Deep Blue", "Cosmic Orange"])
    }

    @Test func aColorIsSavedAndBlackRemovesTheKey() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aColorIsSavedAndBlackRemovesTheKey") }

        let store = FakeSettings()
        var saved = Settings()
        saved.wheelColor = .deepBlue
        saved.save(to: store)
        #expect(store.values["settings.wheelColor"] == "Deep Blue")
        #expect(Settings(from: store).wheelColor == .deepBlue)
        var s = phone()
        s.settings = Settings(from: store)
        #expect(s.wheelColor == .deepBlue)
        saved.wheelColor = .black
        saved.save(to: store)
        #expect(store.values["settings.wheelColor"] == nil)
    }

    @Test func noKeyOrAnUnknownValueIsBlack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noKeyOrAnUnknownValueIsBlack") }

        let store = FakeSettings()
        #expect(Settings(from: store).wheelColor == .black)
        store.values["settings.wheelColor"] = "Gold"
        #expect(Settings(from: store).wheelColor == .black)
        var s = phone()
        s.settings = Settings(from: store)
        #expect(s.wheelColor == .black)
    }

    @Test func theMacStaysBlackAndSavesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacStaysBlackAndSavesNothing") }

        let store = FakeSettings()
        store.values["settings.wheelColor"] = "Red"
        var mac = mainMenu()
        mac.settings = Settings(from: store)
        #expect(mac.wheelColor == .black)
        #expect(mac.settings.wheelColor == .black)
        let written = FakeSettings()
        mac.settings.save(to: written)
        #expect(written.values["settings.wheelColor"] == nil)
    }
}
