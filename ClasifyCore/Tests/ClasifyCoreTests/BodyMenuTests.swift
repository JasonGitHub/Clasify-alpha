import Testing
@testable import ClasifyCore

/// CLA-408 (Jason "i like it send it to build" 23:39 JST 12-26, body-build-spec.md "Behavior"): the
/// iPhone's Settings > Body. A list of six builds that changes the device as the wheel turns, the
/// person's own build behind Custom, and one color screen with three bars. The color rules
/// themselves: `CustomLookTests`.
@Suite struct BodyMenuTests {
    func phone(on: Bool = true) -> AppState {
        var s = mainMenu()
        s.platform = .phone
        s.bodyBuildOff = !on
        return s
    }

    /// Settings with the Body row selected.
    func onRow(_ build: BodyBuild = .invisible) -> AppState {
        var s = phone()
        s.bodyBuild = build
        s.stack.append(Frame(screen: .settings))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .bodies) ?? -1
        return s
    }

    /// The Custom screen, opened from Settings, with `row` selected.
    func onCustom(_ row: Row = .customShell) -> AppState {
        var s = onRow(.custom)
        send(&s, .select, .select)
        s.top.sel = s.rows(for: s.top).firstIndex(of: row) ?? -1
        return s
    }

    @Test func theRowIsRightAboveWheelAndWheelLosesColor() {
        let rows = phone().rows(for: Frame(screen: .settings))
        let at = rows.firstIndex(of: .bodies)
        #expect(at.map { rows[$0 + 1] } == .settingsGroup(.wheel))
        #expect(rows.count == phone(on: false).rows(for: Frame(screen: .settings)).count + 1)
        #expect(phone().rows(for: Frame(screen: .settingsGroup(.wheel))) == [.clicker, .haptics, .holdSwitch])
    }

    @Test func withTheSwitchOffAndOnTheMacNothingChanges() {
        for var s in [phone(on: false), mainMenu()] {
            #expect(!s.rows(for: Frame(screen: .settings)).contains(.bodies))
            s.stack.append(Frame(screen: .settings))
            #expect(!s.choosesBody && s.shownBuild == .invisible)
        }
        #expect(phone(on: false).rows(for: Frame(screen: .settingsGroup(.wheel))) == [.wheelColor, .clicker, .haptics, .holdSwitch])
    }

    @Test func theListOpensOnTheCurrentBuild() {
        #expect(BodyBuild.allCases.map(\.rawValue) == ["Invisible", "Invisible Red", "White", "Graphite", "Silver", "Silver Black", "Custom"])  // the saved values
        #expect(BodyBuild.allCases.map(\.title) == ["Invisible", "Invisible Red", "White", "Black", "Silver", "Silver Black", "Custom"])
        #expect(BodyShell.allCases.map(\.title) == ["Invisible", "White", "Black", "Silver"])
        for (i, build) in BodyBuild.allCases.enumerated() {
            var s = onRow(build)
            send(&s, .select)
            #expect(s.top.screen == .bodies && s.top.sel == i && s.shownBuild == build)
            #expect(s.rows(for: s.top) == BodyBuild.allCases.map { .build($0) })
        }
    }

    @Test func aTurnChangesTheDeviceAtOnceAndStopsAtTheEnds() {
        var s = onRow()
        send(&s, .select)
        var at = 100.0
        func moves(_ d: Int) -> Bool {
            at += 1  // slow turns: quick ones move more rows, as on every list
            var n = s; send(&n, .wheel(d), now: at)
            defer { s = n }
            return wheelMoved(from: s, to: n)
        }
        #expect(!moves(-1) && s.shownBuild == .invisible)
        for build in BodyBuild.allCases.dropFirst() { #expect(moves(1) && s.shownBuild == build) }
        #expect(!moves(1) && s.shownBuild == .custom)
        #expect(moves(-1) && s.shownBuild == .silverBlack && s.top.screen == .bodies)
    }

    @Test func centerOnAFinishedBuildAndMenuGoBackToSettingsAndKeepIt() {
        for (i, build) in BodyBuild.allCases.dropLast().enumerated() {
            for action in [Action.select, .menu] {
                var s = onRow()
                let sel = s.top.sel
                send(&s, .select)
                for _ in 0..<i { send(&s, .wheel(1)) }
                send(&s, action)
                #expect(s.top.screen == .settings && s.top.sel == sel && s.shownBuild == build, "\(build) \(action)")
            }
        }
    }

    @Test func centerOnCustomOpensItAndMenuGoesBackStepByStep() {
        var s = onRow(.custom)
        send(&s, .select, .select)
        #expect(s.top.screen == .customBody && s.top.sel == 0)
        #expect(s.rows(for: s.top) == [.customShell, .customWheel, .customTextMode])
        send(&s, .wheel(1), .select)
        #expect(s.top.screen == .bodyColor(.wheel) && !s.top.screen.isList && s.rows(for: s.top).isEmpty)
        send(&s, .menu)
        #expect(s.top.screen == .customBody && s.top.sel == 1)
        send(&s, .menu)
        #expect(s.top.screen == .bodies && s.top.sel == 6)
        send(&s, .menu)
        #expect(s.top.screen == .settings && s.shownBuild == .custom)
    }

    @Test func shellGoesThroughTheFour() {
        var s = onCustom()
        var seen: [BodyShell] = []
        for _ in 0..<4 { send(&s, .select); seen.append(s.custom.shell) }
        #expect(seen == [.white, .graphite, .silver, .invisible] && s.top.screen == .customBody)
    }

    /// CLA-448: Black is the shell's own black. Every other color, also one mixed near it, stays.
    @Test func aBlackWheelFollowsTheShell() {
        for own in [nil, BodyColor(code: 0x00ff00)] {
            var s = onCustom()
            s.custom = CustomBody(wheel: BodyColor(code: 0x242424), text: own)
            var seen: [UInt32] = []
            for _ in 0..<4 {
                send(&s, .select)
                seen.append(s.custom.wheel.code)
                #expect(s.custom.readyPlace == 2 && s.custom.text == own)
            }
            #expect(seen == [0x242424, 0x202123, 0x202123, 0x242424])
        }
        for color in [BodyColor.start, BodyColor(code: 0xffffff), BodyColor(code: 0xa11d1a), BodyColor(hue: 210, strength: 8, brightness: 14)] {
            var s = onCustom()
            s.custom.wheel = color
            for _ in 0..<4 { send(&s, .select); #expect(s.custom.wheel == color) }
        }
    }

    @Test func wheelTextStartsFromAutosColorAndAutoTakesItAway() {
        var s = onCustom(.customTextMode)
        let auto = s.custom.shownText, look = s.custom.look, sel = s.top.sel
        send(&s, .select)
        #expect(s.custom.text == auto && s.custom.look == look)  // the device does not change
        #expect(s.rows(for: s.top) == [.customShell, .customWheel, .customTextMode, .customText] && s.top.sel == sel)
        send(&s, .wheel(1), .select)
        #expect(s.top.screen == .bodyColor(.text))
        send(&s, .menu, .wheel(-1), .select)
        #expect(s.custom.text == nil && s.rows(for: s.top).count == 3 && s.top.sel == sel)
    }

    @Test func centerGoesToTheNextBarAndTheWheelMovesOnlyThatOne() {
        for part in [BodyColorPart.wheel, .text] {
            var s = onCustom()
            s.custom.text = BodyColor(hue: 30, strength: 40, brightness: 60)
            s.custom.wheel = BodyColor(hue: 90, strength: 60, brightness: 40)
            s.top.sel = part == .wheel ? 1 : 3
            send(&s, .select)
            #expect(s.top.screen == .bodyColor(part))
            if part == .wheel { #expect(s.bodyColorBar == nil); send(&s, .select) }  // CLA-448: the row is first
            for bar in BodyColorBar.allCases {
                #expect(s.bodyColorBar == bar)
                let old = s
                send(&s, .wheel(2))
                #expect(s.custom.color(part) == old.custom.color(part).turned(bar, by: 2) && s.custom != old.custom)
                #expect(wheelMoved(from: old, to: s))
                #expect(part == .wheel ? s.custom.text == old.custom.text : s.custom.wheel == old.custom.wheel)
                send(&s, .select)
            }
            #expect(s.bodyColorBar == (part == .wheel ? nil : .color) && s.top.screen == .bodyColor(part))  // after Brightness, the first again
        }
    }

    /// A step that changes no color is silent, as Brightness at its ends.
    @Test func noColorChangeNoClick() {
        var s = onCustom(.customWheel)
        send(&s, .select)
        #expect(!wheelMoved(from: s, to: s))
    }

    @Test func customStaysWhileAnotherBuildShows() {
        var s = onCustom()
        s.custom = CustomBody(shell: .silver, wheel: BodyColor(hue: 200, strength: 48, brightness: 52), text: BodyColor(hue: 8, strength: 4, brightness: 96))
        let mine = s.custom
        send(&s, .menu)
        for _ in 0..<3 { send(&s, .wheel(-1)) }
        #expect(s.shownBuild == .graphite && s.custom == mine)
        for _ in 0..<3 { send(&s, .wheel(1)) }
        #expect(s.shownBuild == .custom && s.custom == mine)
    }

    /// Both metal shells wait drawn on every screen that can lead to a new shell.
    @Test func theShellsWaitOnSettingsAndTheBodyScreens() {
        var s = phone()
        #expect(!s.choosesBody)
        for screen in [Screen.settings, .bodies, .customBody, .bodyColor(.wheel), .bodyColor(.text)] {
            s.stack.append(Frame(screen: screen))
            #expect(s.choosesBody, "\(screen)")
        }
        for screen in [Screen.settingsGroup(.wheel), .now] {
            s.stack.append(Frame(screen: screen))
            #expect(!s.choosesBody, "\(screen)")
        }
    }

    /// As every Settings screen: Now Playing opens over it after a rest, and it counts as Settings.
    @Test func theNewScreensAreSettingsScreens() {
        for screen in [Screen.bodies, .customBody, .bodyColor(.wheel), .bodyColor(.text)] {
            var s = playing()
            s.platform = .phone
            (s.isPlaying, s.lastInputAt) = (true, 0)
            s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: screen)]
            #expect(s.idleNowDue(at: AppState.idleNowAfter + 1) && screen.eventName == "settings", "\(screen)")
        }
    }

    @Test func aResetKeepsTheBuildAndCustom() {
        var s = phone()
        s.bodyBuild = .custom
        s.custom = CustomBody(shell: .graphite, wheel: BodyColor(hue: 8, strength: 80, brightness: 60))
        let mine = s.custom
        send(&s, .reset)
        #expect(s.shownBuild == .custom && s.custom == mine)
    }
}
