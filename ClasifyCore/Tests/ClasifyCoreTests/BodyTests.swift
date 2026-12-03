import Testing
@testable import ClasifyCore

/// CLA-196 (Jason 12-03): the Body setting, Classic or Nano, only with the test flag `body.on`.
/// Each body keeps its own color; the classic only ever has Black or Silver.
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
        var s = settings(flag: false)
        #expect(s.rows(for: s.top) == [.service, .shuffle, .repeatMode, .albumArt, .deviceColor, .clicker, .menuBar, .about, .logOut])
        s.body = .nano; s.nanoColor = .pink  // a nano chosen before the flag went off
        #expect(s.shownBody == .classic && s.color == .silver && s.shownColor == .silver)
        select(&s, .deviceColor)
        #expect(s.deviceColor == .black && s.nanoColor == .pink)
        select(&s, .deviceColor)
        #expect(s.deviceColor == .silver && s.body == .nano && s.shownBody == .classic)  // Black and Silver only
    }

    @Test func onTheBodyRowIsAboveColorAndEachBodyKeepsItsColor() {
        var s = settings(flag: true)
        #expect(s.rows(for: s.top) == [.service, .shuffle, .repeatMode, .albumArt, .body, .deviceColor, .clicker, .menuBar, .about, .logOut])
        select(&s, .body)
        #expect(s.body == .nano && s.shownBody == .nano && s.color == .silver && s.top.screen == .settings)
        var seen: [DeviceColor] = []
        for _ in 0..<6 {
            select(&s, .deviceColor)
            seen.append(s.color)
        }
        #expect(seen == [.pink, .blue, .green, .red, .black, .silver])  // the nano's six, in a loop
        select(&s, .deviceColor)
        #expect(s.nanoColor == .pink && s.deviceColor == .silver)
        select(&s, .body)
        #expect(s.body == .classic && s.color == .silver && s.shownColor == .silver)  // the classic's own
        select(&s, .body)
        #expect(s.color == .pink)  // and the nano's
    }

    @Test func theColorStepListsTheShownBodysColors() {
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
        #expect(s.nanoColor == .red && s.deviceColor == .pink)
        s.body = .classic
        #expect(s.color == .black)
    }

    @Test func theBodyIsSavedOnlyWithTheFlag() {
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
        #expect(unknown.body == .classic && unknown.nanoColor == .silver)
        var s = AppState()
        s.settings = saved
        #expect(s.settings == saved && s.shownBody == .nano && s.color == .red)
    }
}
