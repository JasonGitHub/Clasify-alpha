import Testing
@testable import ClasifyCore

/// CLA-360 (Jason "ok" 14:46 JST 12-17): the iPhone's Settings row "Brightness", after Screen,
/// opens a screen with one bar. The wheel moves it in 20 steps, as the volume bar; the drawn
/// screen shows at `screenDim` = 0.40 + 0.60 x level. Full by default; saved only below full.
/// The phone's own brightness is not touched. The Mac has no row.
@Suite struct BrightnessTests {
    func phone() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        return s
    }

    /// Settings, with the Brightness row selected.
    func onRow() -> AppState {
        var s = phone()
        s.stack.append(Frame(screen: .settings))
        s.stack.append(Frame(screen: .settingsGroup(.screen)))  // CLA-373: in the Screen group
        s.top.sel = s.rows(for: s.top).firstIndex(of: .brightness) ?? -1
        return s
    }

    /// The Brightness screen.
    func open() -> AppState {
        var s = onRow()
        send(&s, .select)
        return s
    }

    @Test func onlyThePhoneHasTheRowAfterScreenAndBeforeScreenOn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasTheRowAfterScreenAndBeforeScreenOn") }

        #expect(Features(.phone).brightness && !Features(.mac).brightness && !Features(.macStore).brightness)
        let rows = phone().rows(for: Frame(screen: .settingsGroup(.screen)))  // CLA-373: in the Screen group
        let at = rows.firstIndex(of: .brightness)
        #expect(at.map { rows[$0 - 1] } == .screenGlass && at.map { rows[$0 + 1] } == .keepScreenOn)
        #expect(!mainMenu().rows(for: Frame(screen: .settings)).contains(.brightness))
    }

    @Test func theRowOpensTheBrightnessScreenAndMenuGoesBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRowOpensTheBrightnessScreenAndMenuGoesBack") }

        var s = onRow()
        let sel = s.top.sel
        send(&s, .select)
        #expect(s.top.screen == .brightness && !s.top.screen.isList && s.rows(for: s.top).isEmpty)
        send(&s, .menu)
        #expect(s.top.screen == .settingsGroup(.screen) && s.top.sel == sel)  // CLA-373: back to the Screen group
    }

    @Test func theWheelMovesTheLevelInTwentySteps() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWheelMovesTheLevelInTwentySteps") }

        var s = open()
        #expect(s.brightness == 100 && s.screenDim == 1)  // full by default: today's look
        func moves(_ d: Int) -> Bool {
            var n = s; send(&n, .wheel(d))
            defer { s = n }
            return wheelMoved(from: s, to: n)
        }
        #expect(!moves(1))  // full is the right end: no tick
        #expect(moves(-1) && s.brightness == 95)
        #expect(moves(-9) && s.brightness == 50)
        #expect(moves(-30) && s.brightness == 0)
        #expect(!moves(-1) && s.brightness == 0)  // the left end: no tick
        #expect(moves(20) && s.brightness == 100)
        #expect(s.top.screen == .brightness)  // the wheel stays on the screen
    }

    @Test func theDimFactorGoesFromFortyPercentToFull() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theDimFactorGoesFromFortyPercentToFull") }

        var s = phone()
        for (level, dim) in [(100, 1.0), (50, 0.7), (0, 0.4), (95, 0.97)] {
            s.brightness = level
            #expect(abs(s.screenDim - dim) < 1e-9)
        }
    }

    @Test func belowFullIsSavedAndFullWritesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) belowFullIsSavedAndFullWritesNothing") }

        let store = FakeSettings()
        var saved = Settings()
        #expect(saved.brightness == 100)
        saved.save(to: store)
        #expect(store.values["settings.brightness"] == nil)  // absent = full
        saved.brightness = 45
        saved.save(to: store)
        #expect(store.values["settings.brightness"] == "45")
        #expect(Settings(from: store).brightness == 45)
        store.values["settings.brightness"] = "dim"
        #expect(Settings(from: store).brightness == 100)  // an unknown value reads as full
        store.values["settings.brightness"] = "140"
        #expect(Settings(from: store).brightness == 100)
        store.values["settings.brightness"] = "-5"
        #expect(Settings(from: store).brightness == 0)
        // The wheel's level reaches the settings that the Store saves.
        var s = open()
        send(&s, .wheel(-4))
        #expect(s.settings.brightness == 80)
    }

    /// The Mac never dims, even with a saved value from elsewhere.
    @Test func theMacStaysFull() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacStaysFull") }

        var s = mainMenu()
        var saved = Settings()
        saved.brightness = 30
        s.settings = saved
        #expect(s.brightness == 100 && s.screenDim == 1)
        var p = phone()
        p.settings = saved
        #expect(p.brightness == 30)
    }

    /// CTO point 5: Keep Screen On's dark look and its wake do not touch the level. The dark
    /// look is drawn from the dimmed screen; the first touch lights it at the same level.
    @Test func screenOnsDarkAndWakeKeepTheLevel() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) screenOnsDarkAndWakeKeepTheLevel") }

        var s = open()
        send(&s, .wheel(-10))
        s.keepScreenOn = true
        s.backlightDark = true
        #expect(s.brightness == 50)
        send(&s, .wheel(1))  // the first touch only lights the screen
        #expect(!s.backlightDark && s.brightness == 50 && s.screenDim == 0.7)
        s.backlightDark = true
        send(&s, .wake)
        #expect(!s.backlightDark && s.brightness == 50)
    }

    /// CTO on #968: Center does nothing on the Brightness screen (not a list, no row); Play,
    /// Next and Prev do what they do on Settings with a song playing: the same effects.
    @Test func centerDoesNothingAndPlayNextPrevWorkAsOnSettings() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) centerDoesNothingAndPlayNextPrevWorkAsOnSettings") }

        func playingOn(_ brightness: Bool) -> AppState {
            var s = playing(2)
            s.platform = .phone
            s.stack.append(Frame(screen: .settings))
            s.stack.append(Frame(screen: .settingsGroup(.screen)))  // CLA-373
            s.top.sel = s.rows(for: s.top).firstIndex(of: .brightness) ?? -1
            if brightness { send(&s, .select) }
            return s
        }
        var s = playingOn(true)
        #expect(s.top.screen == .brightness)
        let before = s
        #expect(send(&s, .select).isEmpty && s == before)
        for action in [Action.play, .next, .prev] {
            var onScreen = playingOn(true), onSettings = playingOn(false)
            let a = send(&onScreen, action), b = send(&onSettings, action)
            #expect(!a.isEmpty && a == b, "\(action)")
            #expect(onScreen.top.screen == .brightness && onScreen.isPlaying == onSettings.isPlaying)
        }
    }

    /// CTO on #968: the Store writes `settings.brightness` at every wheel step (it saves the
    /// settings whenever they change), and removes it at full. Leaving writes nothing more.
    @MainActor @Test func everyStepIsWrittenAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) everyStepIsWrittenAtOnce") }

        var start = phone()
        start.stack += [Frame(screen: .settings), Frame(screen: .brightness)]
        let saved = FakeSettings()
        start.settings.save(to: saved)
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: start,
                          env: Dependencies(now: { 100 }, random: { _ in 0 }), settings: saved, platform: .phone)
        #expect(store.state.top.screen == .brightness && saved.values["settings.brightness"] == nil)
        store.send(.wheel(-1))
        #expect(saved.values["settings.brightness"] == "95")
        store.send(.wheel(-1))
        #expect(saved.values["settings.brightness"] == "90")
        store.send(.wheel(2))
        #expect(saved.values["settings.brightness"] == nil)  // full: the key goes
        store.send(.wheel(-2))
        #expect(saved.values["settings.brightness"] == "90")
        let writes = saved.writes
        store.send(.menu)
        #expect(store.state.top.screen == .settings && saved.writes == writes && saved.values["settings.brightness"] == "90")
    }
}
