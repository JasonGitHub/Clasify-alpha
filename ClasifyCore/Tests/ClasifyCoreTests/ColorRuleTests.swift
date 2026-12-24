import Testing
@testable import ClasifyCore

/// CLA-196 color rule (Jason 01:22-01:23 JST 12-04): the device has one color, and a Body
/// change keeps it. A Nano-only color (Pink, Blue, Green, Red) turns the Classic Black, and the
/// old color is not remembered: back on the Nano it is Black.
@Suite struct ColorRuleTests {
    /// Settings with the flag on, on the given body and color.
    func settings(_ body: DeviceBody, _ color: DeviceColor) -> AppState {
        var s = mainMenu()
        s.bodyOn = true
        s.stack.append(Frame(screen: .settings))
        s.setBody(body)
        s.color = color
        return s
    }

    func select(_ s: inout AppState, _ row: Row) {
        s.top.sel = s.rows(for: s.top).firstIndex(of: row) ?? -1
        send(&s, .select)
    }

    @Test func aBlackOrSilverDeviceKeepsItsColorOnEveryBody() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBlackOrSilverDeviceKeepsItsColorOnEveryBody") }

        for color in [DeviceColor.black, .silver] {
            var s = settings(.classic, color)
            select(&s, .body)
            #expect(s.body == .nano && s.color == color && s.shownColor == color, "\(color)")
            select(&s, .body)
            #expect(s.body == .classic && s.color == color && s.shownColor == color, "\(color)")
        }
    }

    @Test func aNanoOnlyColorTurnsTheClassicBlackAndIsNotRemembered() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNanoOnlyColorTurnsTheClassicBlackAndIsNotRemembered") }

        for color in [DeviceColor.pink, .blue, .green, .red] {
            var s = settings(.nano, color)
            #expect(s.color == color)
            select(&s, .body)
            #expect(s.body == .classic && s.color == .black && s.deviceColor == .black, "\(color)")
            select(&s, .body)
            #expect(s.body == .nano && s.color == .black && s.nanoColor == .black, "\(color)")
        }
    }

    @Test func theColorRowSetsTheOneColor() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theColorRowSetsTheOneColor") }

        var s = settings(.classic, .black)
        select(&s, .deviceColor)
        #expect(s.color == .silver && s.deviceColor == .silver && s.nanoColor == .silver)
        select(&s, .body)
        select(&s, .deviceColor)
        #expect(s.color == .pink && s.nanoColor == .pink && s.deviceColor == .black)
    }

    /// The setup steps: Pick Your myPod tries the other body on in the one color, and a pick
    /// keeps the color by the rule.
    @Test func setupKeepsTheColorAndDropsANanoOnlyColor() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) setupKeepsTheColorAndDropsANanoOnlyColor") }

        var s = activatedMac()
        s.bodyOn = true
        send(&s, .spotifyAppFound(true), .launch, .restored(token: 1, ok: false), .select)  // Hello, then Pick Your myPod
        send(&s, .wheel(1), .select)  // the Nano (no setup step before)
        #expect(s.top.screen == .color && s.body == .nano && s.shownColor == .black)
        send(&s, .wheel(1), now: 101)
        send(&s, .wheel(1), now: 102)
        #expect(s.shownColor == .pink)
        s.color = s.shownColor  // as `.color(.pink)` does, without going on to the music pick
        send(&s, .menu)
        #expect(s.top.screen == .pickBody && s.shownBody == .nano && s.shownColor == .pink)
        send(&s, .wheel(-1), now: 102.5)
        #expect(s.shownBody == .classic && s.shownColor == .black)  // the Classic tries on Black
        send(&s, .select)
        #expect(s.body == .classic && s.deviceColor == .black && s.top.screen == .color && s.shownColor == .black)
        send(&s, .menu)
        send(&s, .wheel(1), now: 103)
        #expect(s.shownBody == .nano && s.shownColor == .black)  // the Pink is gone
        send(&s, .select)
        send(&s, .wheel(1), now: 104)
        send(&s, .select)
        #expect(s.body == .nano && s.nanoColor == .silver && s.deviceColor == .silver)
    }

    @Test func aPickOfTheSameBodyChangesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPickOfTheSameBodyChangesNothing") }

        var s = settings(.nano, .green)
        s.setBody(.nano)
        #expect(s.nanoColor == .green && s.deviceColor == .black && s.color == .green)
    }

    /// `settings.nanoColor` stays: it holds the color while the body is the Nano. Values saved
    /// under the old rule (each body kept its own) load as the saved body's one color.
    @Test func oldSavedColorsLoadAsTheSavedBodysColor() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) oldSavedColorsLoadAsTheSavedBodysColor") }

        let store = FakeSettings()
        store.values = ["settings.body": "Nano", "settings.nanoColor": "Pink", "settings.deviceColor": "Silver"]
        let nano = Settings(from: store)
        #expect(nano.body == .nano && nano.nanoColor == .pink && nano.deviceColor == .black)
        store.values = ["settings.body": "Nano", "settings.nanoColor": "Silver", "settings.deviceColor": "Black"]
        #expect(Settings(from: store).deviceColor == .silver)
        store.values = ["settings.body": "Classic", "settings.nanoColor": "Pink", "settings.deviceColor": "Silver"]
        let classic = Settings(from: store)
        #expect(classic.nanoColor == .silver && classic.deviceColor == .silver)
        store.values["body.on"] = "false"  // the kill switch: nothing changes, as before
        let off = Settings(from: store)
        #expect(off.nanoColor == .pink && off.deviceColor == .silver)
    }

    @Test func theFlagOffKeepsTheOldBehavior() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFlagOffKeepsTheOldBehavior") }

        var s = mainMenu()
        s.body = .nano; s.nanoColor = .pink; s.deviceColor = .silver
        s.color = .black
        #expect(s.deviceColor == .black && s.nanoColor == .pink && s.color == .black)
    }
}
