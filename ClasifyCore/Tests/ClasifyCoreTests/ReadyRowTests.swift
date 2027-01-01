import Testing
@testable import ClasifyCore

/// CLA-448 (Jason "build" 21:00 JST 12-30, Designer 2's ready-colors/spec.md) and
/// CLA-449 (Jason "build" 01:05 JST 12-31): the row of ready colors on Settings > Body > Custom >
/// Wheel Color, always ten; the last is Custom. The colors themselves: `CustomLookTests`.
@Suite struct ReadyRowTests {
    /// The Wheel Color screen, opened from Custom.
    func open(_ wheel: BodyColor, shell: BodyShell = .invisible, text: BodyColor? = nil) -> AppState {
        var s = BodyMenuTests().onCustom(.customWheel)
        s.custom = CustomBody(shell: shell, wheel: wheel, text: text)
        send(&s, .select)
        return s
    }

    /// One step, and whether the wheel clicks.
    func turn(_ s: inout AppState, _ d: Int) -> Bool {
        let old = s
        send(&s, .wheel(d))
        return wheelMoved(from: old, to: s)
    }

    /// Custom's color before the person mixes one.
    static let defaults: [(BodyShell, UInt32)] = [(.invisible, 0x242424), (.white, 0x242424), (.graphite, 0x202123), (.silver, 0xffffff)]

    @Test func itOpensOnTheWheelsColor() {
        for (shell, custom) in Self.defaults {
            for (place, ready) in CustomLook.readyWheels.enumerated() {
                let s = open(BodyColor(code: ready.code(on: shell)), shell: shell)
                let codes = CustomLook.readyWheels.map { $0.code(on: shell) } + [custom]
                #expect(s.readyRow == ReadyRow(name: ready.name, codes: codes, chosen: place, active: true))
            }
        }
        let mine = BodyColor(hue: 120, strength: 60, brightness: 52), s = open(mine)
        #expect(s.readyRow.name == "Custom" && s.readyRow.chosen == 9 && s.readyRow.codes.count == 10 && s.readyRow.codes[9] == mine.code)
    }

    @Test func aStepIsOneColorAndTheEndsAreSilent() {
        for (shell, custom) in Self.defaults {
            var s = open(BodyColor(code: 0xffffff), shell: shell)
            #expect(!turn(&s, -1) && s.custom.wheel.code == 0xffffff)
            for ready in CustomLook.readyWheels.dropFirst() {
                #expect(turn(&s, 1) && s.custom.wheel.code == ready.code(on: shell) && s.readyRow.name == ready.name)
            }
            // Onto Custom, with nothing mixed: the shell's own wheel color, at once, and Back is Cosmic Orange.
            #expect(turn(&s, 1) && s.custom.wheel.code == custom && s.readyRow.name == "Custom" && s.readyRow.chosen == 9)
            #expect(!turn(&s, 1) && !turn(&s, 3) && s.readyRow.chosen == 9)
            #expect(turn(&s, -1) && s.readyRow.name == "Cosmic Orange" && s.custom.wheel.code == 0xa75a26)
            #expect(turn(&s, -1) && s.readyRow.name == "Red")
        }
    }

    /// Custom starts with the code of Black or White. The row still stands on Custom, through the
    /// center presses and the bars, and a new open shows the ready color.
    @Test func customWithTheShellsColorIsStillCustom() {
        for (shell, custom) in Self.defaults {
            var s = open(BodyColor(code: 0xa75a26), shell: shell)
            #expect(turn(&s, 1) && s.custom.readyPlace == (shell == .silver ? 0 : 2))
            for bar in [BodyColorBar.color, .strength, .brightness, nil] {
                send(&s, .select)
                #expect(s.bodyColorBar == bar && s.readyRow.name == "Custom" && s.readyRow.chosen == 9 && s.custom.wheel.code == custom)
            }
            send(&s, .select)
            #expect(turn(&s, 3) && s.custom.wheel == BodyColor(code: custom).turned(.color, by: 3) && s.custom.wheel.code != custom)
            #expect(s.readyRow.name == "Custom" && s.readyRow.chosen == 9 && s.readyRow.codes[9] == s.custom.wheel.code)

            var again = open(BodyColor(code: 0xa75a26), shell: shell)
            #expect(turn(&again, 1))
            send(&again, .menu, .select)
            #expect(again.custom.wheel.code == custom && again.readyRow.name == (shell == .silver ? "White" : "Black"))
            #expect(again.readyRow.codes[9] == custom)
        }
    }

    /// Mixed into exactly a ready color, Custom stays, and the step to that color still clicks.
    @Test func aMixThatIsAReadyColorIsStillCustom() {
        var s = open(BodyColor(code: 0xa75a26).turned(.brightness, by: 1))
        send(&s, .select, .select, .select)
        #expect(turn(&s, -1))
        s.custom.wheel = BodyColor(code: 0xa75a26)
        #expect(s.readyRow.name == "Custom" && s.readyRow.codes[8] == s.readyRow.codes[9])
        send(&s, .select)
        #expect(turn(&s, -1) && s.readyRow.name == "Cosmic Orange")
        #expect(turn(&s, 1) && s.readyRow.name == "Custom")
    }

    @Test func aBarStepMixesCustomAndItStaysWhileTheScreenIsOpen() {
        var s = open(BodyColor(code: 0xa75a26))
        send(&s, .select, .select, .select)
        #expect(s.bodyColorBar == .brightness && !s.readyRow.active && s.readyRow.codes[9] == 0x242424)
        #expect(turn(&s, 1) && s.custom.wheel == BodyColor(code: 0xa75a26).turned(.brightness, by: 1))
        let mine = s.custom.wheel
        #expect(s.readyRow == ReadyRow(name: "Custom", codes: CustomLook.readyWheels.map(\.code) + [mine.code], chosen: 9, active: false))
        send(&s, .select)
        #expect(!turn(&s, 1) && s.custom.wheel == mine)
        #expect(turn(&s, -1) && s.readyRow.name == "Cosmic Orange" && s.readyRow.codes.last == mine.code)
        for _ in 0..<8 { #expect(turn(&s, -1)) }
        #expect(s.readyRow.chosen == 0 && s.readyRow.codes.count == 10)
        for _ in 0..<9 { #expect(turn(&s, 1)) }
        #expect(s.custom.wheel == mine && !turn(&s, 1))
        // Another mix from a ready color takes its place.
        #expect(turn(&s, -2) && s.readyRow.name == "Red")
        send(&s, .select)
        #expect(turn(&s, 4) && s.readyRow.chosen == 9 && s.readyRow.codes.last == BodyColor(code: 0xa11d1a).turned(.color, by: 4).code)
    }

    /// Only the color on the wheel stays after MENU; the settings hold no other one.
    @Test func menuKeepsTheColorAndForgetsTheMixedOne() {
        var s = open(BodyColor(hue: 120, strength: 60, brightness: 52), text: BodyColor(code: 0x202020))
        let store = FakeSettings()
        #expect(turn(&s, -1))
        s.settings.save(to: store)
        #expect(store.values["settings.customWheel"] == BodyColor(code: 0xa75a26).saved)
        #expect(Set(store.values.keys).isSubset(of: keys(open(BodyColor(code: 0xa75a26), text: BodyColor(code: 0x202020)))))
        send(&s, .menu)
        #expect(s.top.screen == .customBody && s.custom == CustomBody(wheel: BodyColor(code: 0xa75a26), text: BodyColor(code: 0x202020)))
        send(&s, .select)
        #expect(s.readyRow.codes[9] == 0x242424 && s.readyRow.chosen == 8 && s.bodyColorBar == nil)
    }

    func keys(_ s: AppState) -> Set<String> {
        let store = FakeSettings()
        s.settings.save(to: store)
        return Set(store.values.keys)
    }

    /// A bar step that changes nothing mixes nothing.
    @Test func aSilentBarStepMixesNothing() {
        var s = open(BodyColor(code: 0xffffff))
        send(&s, .select, .select, .select)
        #expect(!turn(&s, 1) && s.readyRow.codes[9] == 0x242424 && s.readyRow.name == "White")
    }

    @Test func theTextScreenHasNoRow() {
        var s = BodyMenuTests().onCustom()
        s.custom.text = BodyColor(code: 0xffffff)
        s.top.sel = 3
        send(&s, .select)
        #expect(s.top.screen == .bodyColor(.text) && s.bodyColorBar == .color && !s.readyRow.active)
        let wheel = s.custom.wheel
        #expect(turn(&s, 1) && s.custom.text == BodyColor(code: 0xffffff).turned(.color, by: 1) && s.custom.wheel == wheel)
    }
}
