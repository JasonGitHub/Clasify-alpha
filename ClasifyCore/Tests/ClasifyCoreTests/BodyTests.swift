import Testing
@testable import ClasifyCore

/// CLA-196 (Jason 12-03): the Body setting, Classic or Nano, only with the test flag `body.on`.
/// The device has one color; the classic only ever has Black or Silver.
@Suite struct BodyTests {
    /// Settings, with the flag as given, Silver on the classic.
    func settings(flag: Bool) -> AppState {
        var s = mainMenu()
        s.bodyOn = flag
        s.deviceColor = .silver
        s.stack.append(Frame(screen: .settings))
        return s
    }

    func select(_ s: inout AppState, _ row: Row) {
        s.top.sel = s.rows(for: s.top).firstIndex(of: row) ?? -1
        send(&s, .select)
    }

    @Test func offTheRowsAndColorsAreTheClassicsAndANanoChoiceIsIgnored() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offTheRowsAndColorsAreTheClassicsAndANanoChoiceIsIgnored") }

        var s = settings(flag: false)
        #expect(s.rows(for: s.top) == [.service, .shuffle, .repeatMode, .deviceColor, .clicker, .menuBar, .about, .logOut])
        s.body = .nano; s.nanoColor = .pink  // a nano chosen before the flag went off
        #expect(s.shownBody == .classic && s.color == .silver && s.shownColor == .silver)
        select(&s, .deviceColor)
        #expect(s.deviceColor == .black && s.nanoColor == .pink)
        select(&s, .deviceColor)
        #expect(s.deviceColor == .silver && s.body == .nano && s.shownBody == .classic)  // Black and Silver only
    }

    @Test func onTheBodyRowIsAboveColorAndTheDeviceKeepsItsOneColor() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onTheBodyRowIsAboveColorAndTheDeviceKeepsItsOneColor") }

        var s = settings(flag: true)
        #expect(s.rows(for: s.top) == [.service, .shuffle, .repeatMode, .body, .deviceColor, .clicker, .menuBar, .about, .logOut])
        select(&s, .body)
        #expect(s.body == .nano && s.shownBody == .nano && s.color == .silver && s.top.screen == .settings)  // the Classic's Silver stays
        var seen: [DeviceColor] = []
        for _ in 0..<6 {
            select(&s, .deviceColor)
            seen.append(s.color)
        }
        #expect(seen == [.pink, .blue, .green, .red, .black, .silver])  // the nano's six, in a loop
        select(&s, .deviceColor)
        #expect(s.nanoColor == .pink && s.deviceColor == .black)
        select(&s, .body)
        #expect(s.body == .classic && s.color == .black && s.shownColor == .black)  // a Nano-only color: Black
        select(&s, .body)
        #expect(s.color == .black)  // and the Pink is not remembered
    }

    @Test func theColorStepListsTheShownBodysColors() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theColorStepListsTheShownBodysColors") }

        var s = activatedMac()
        s.bodyOn = true; s.body = .nano; s.nanoColor = .green
        send(&s, .spotifyAppFound(true), .launch, .restored(token: 1, ok: false), .select, .select)  // Hello, then Nano on Pick Your myPod
        #expect(s.top.screen == .color && s.rows(for: s.top) == DeviceColor.allCases.map { .color($0) })
        #expect(s.top.sel == 4 && s.shownColor == .green)
        send(&s, .wheel(-1))
        #expect(s.shownColor == .blue)  // a turn tries the color on
        send(&s, .select)
        #expect(s.nanoColor == .blue && s.deviceColor == .black)
        s.bodyOn = false
        #expect(s.color == .black && s.shownColor == .black)  // flag off: the classic everywhere
    }

    /// The classic never holds or shows a nano color: a saved one, a set one, or the flag
    /// turned off after a nano pick.
    @Test func theClassicNeverHasANanoColor() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theClassicNeverHasANanoColor") }

        let store = FakeSettings()
        store.values = ["settings.deviceColor": "Pink"]
        #expect(Settings(from: store).deviceColor == .black)
        store.values["setup.done"] = "true"
        #expect(Settings(from: store).deviceColor == .silver)  // as with no saved color
        var s = AppState()
        s.color = .red
        #expect(s.deviceColor == .black && s.color == .black)
        s.deviceColor = .pink  // a bad value can only come from code
        #expect(s.color == .black && s.shownColor == .black)
        s.bodyOn = true; s.body = .nano
        s.color = .red
        #expect(s.nanoColor == .red && s.deviceColor == .black)
        s.body = .classic
        #expect(s.color == .black)
    }

    /// Jason 01:25 JST 12-04: Body is on when `body.on` is not set. "false" (or any value but
    /// "true" or "1") turns it off. myPod never writes the key.
    @Test func theFlagIsOnWhenNotSetAndAFalseTurnsItOff() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFlagIsOnWhenNotSetAndAFalseTurnsItOff") }

        let store = FakeSettings()
        #expect(Settings(from: store).bodyOn)
        for (value, on) in [("true", true), ("1", true), ("false", false), ("0", false), ("no", false)] {
            store.values["body.on"] = value
            #expect(Settings(from: store).bodyOn == on, "\(value)")
        }
        let fresh = FakeSettings()
        Settings(from: fresh).save(to: fresh)
        #expect(fresh.values["body.on"] == nil && fresh.values["settings.body"] == "Classic" && fresh.values["settings.nanoColor"] == "Black")
    }

    /// Jason 01:29 JST 12-04: the Nano starts Black, so the setup color step starts on Black.
    @Test func theNanoStartsBlack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNanoStartsBlack") }

        #expect(AppState().nanoColor == .black && Settings().nanoColor == .black)
        var s = AppState()
        s.bodyOn = true; s.body = .nano
        #expect(s.color == .black && s.shownColor == .black)
        var setup = activatedMac()
        setup.bodyOn = true; setup.body = .nano
        send(&setup, .spotifyAppFound(true), .launch, .restored(token: 1, ok: false), .select, .select)  // Hello, then Nano
        #expect(setup.top.screen == .color && setup.top.sel == 0 && setup.shownColor == .black)
    }

    @Test func theBodyIsSavedOnlyWithTheFlag() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theBodyIsSavedOnlyWithTheFlag") }

        let off = FakeSettings()
        var saved = Settings()
        saved.body = .nano; saved.nanoColor = .red
        saved.save(to: off)
        #expect(off.values["settings.body"] == nil && off.values["settings.nanoColor"] == nil && off.values["body.on"] == nil)
        let on = FakeSettings()
        on.values["body.on"] = "1"
        saved.bodyOn = true
        saved.save(to: on)
        #expect(on.values["settings.body"] == "Nano" && on.values["settings.nanoColor"] == "Red" && on.values["body.on"] == "1")
        #expect(Settings(from: on) == saved)
        on.values["settings.body"] = "Mini"; on.values["settings.nanoColor"] = "Gold"
        let unknown = Settings(from: on)
        #expect(unknown.body == .classic && unknown.nanoColor == .black)
        var s = AppState()
        s.settings = saved
        #expect(s.settings == saved && s.shownBody == .nano && s.color == .red)
    }
}
