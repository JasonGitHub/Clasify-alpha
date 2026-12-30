import Testing
@testable import ClasifyCore

/// CLA-408: the iPhone's body and custom colors are saved in 4 keys (Jason "ok" 23:41 JST 12-26),
/// and the old Wheel › Color value moves over once. The old key is only read, never removed, so an
/// older build still shows the person's color.
@Suite struct BodySavedTests {
    static let new = ["settings.bodyBuild", "settings.customShell", "settings.customWheel", "settings.customText"]

    /// A launch: the saved values go into a phone's state, as `Store.init` does it.
    func launch(_ store: FakeSettings, _ platform: Platform = .phone, on: Bool = true) -> AppState {
        var s = mainMenu()
        s.platform = platform
        s.bodyBuildOff = !on
        s.settings = Settings(from: store)
        return s
    }

    func store(_ values: [String: String]) -> FakeSettings {
        let store = FakeSettings()
        for (key, value) in values { store.values[key] = value }
        return store
    }

    // MARK: The move

    @Test func eachOldWheelColorMovesToTheSameDevice() {
        for old in WheelColor.allCases {
            let s = launch(store(old == .black ? [:] : ["settings.wheelColor": old.rawValue]))
            #expect(s.shownBuild == (old == .black ? .invisible : .custom), "\(old)")
            guard old != .black else { continue }
            #expect(s.custom.shell == .invisible && s.custom.text == nil, "\(old)")
            #expect(s.custom.wheel == CustomBody(old: old).wheel, "\(old)")  // the exact old color
        }
    }

    @Test func noKeyOrAnUnknownOldColorIsInvisible() {
        for values in [[:], ["settings.wheelColor": "Gold"], ["settings.wheelColor": "Black"]] {
            let s = launch(store(values))
            #expect(s.shownBuild == .invisible && s.custom == CustomBody())
        }
    }

    /// The same device at a second launch, before the first save and after it. The old key stays.
    @Test func aSecondLaunchShowsTheSame() {
        let saved = store(["settings.wheelColor": "Red"])
        let first = launch(saved)
        #expect(launch(saved).custom == first.custom && launch(saved).shownBuild == .custom)
        #expect(saved.values == ["settings.wheelColor": "Red"])  // a launch writes nothing
        first.settings.save(to: saved)
        #expect(saved.values["settings.wheelColor"] == "Red")
        #expect(launch(saved).custom == first.custom && launch(saved).shownBuild == .custom)
    }

    /// Deep Blue too: it is the default custom color, so only the build's own key tells.
    @Test func anOldColorThenInvisibleStaysInvisible() {
        for old in WheelColor.allCases where old != .black {
            let saved = store(["settings.wheelColor": old.rawValue])
            var s = launch(saved)
            s.bodyBuild = .invisible
            s.settings.save(to: saved)
            #expect(saved.values["settings.bodyBuild"] == "Invisible", "\(old)")
            #expect(saved.values["settings.wheelColor"] == old.rawValue)
            #expect(launch(saved).shownBuild == .invisible, "\(old)")
        }
    }

    /// Any one of the 4 keys, also with a bad value, ends the move.
    @Test func oneNewKeyEndsTheMove() {
        for key in Self.new {
            let s = launch(store(["settings.wheelColor": "Red", key: "?"]))
            #expect(s.shownBuild == .invisible && s.custom == CustomBody(), "\(key)")
        }
    }

    // MARK: The 4 keys

    @Test func everyBuildComesBack() {
        for build in BodyBuild.allCases {
            let saved = FakeSettings()
            var s = launch(saved)
            s.bodyBuild = build
            s.settings.save(to: saved)
            #expect(saved.values["settings.bodyBuild"] == build.rawValue)
            #expect(launch(saved).shownBuild == build)
        }
    }

    /// CLA-445: a phone that saved Graphite, as a build or as a Custom shell, opens on Black, and
    /// saves the same value again.
    @Test func aSavedGraphiteOpensAsBlack() {
        let saved = store(["settings.bodyBuild": "Graphite", "settings.customShell": "Graphite"])
        let s = launch(saved)
        #expect(s.shownBuild == .graphite && s.shownBuild.title == "Black" && s.custom.shell.title == "Black")
        s.settings.save(to: saved)
        #expect(saved.values["settings.bodyBuild"] == "Graphite" && saved.values["settings.customShell"] == "Graphite")
        #expect(launch(store(["settings.bodyBuild": "Black"])).shownBuild == .invisible, "Black is no saved value")
    }

    /// The colors come back exactly, with uneven numbers too, also while another build shows.
    @Test func aCustomBodyComesBackExactly() {
        for shell in BodyShell.allCases {
            for text in [nil, BodyColor(hue: 7.5, strength: 60, brightness: 100)] {
                for build in [BodyBuild.custom, .silver] {
                    let saved = FakeSettings()
                    var s = launch(saved)
                    s.custom = CustomBody(shell: shell, wheel: BodyColor(hue: 0.1 + 0.2, strength: 100.0 / 3, brightness: 200.0 / 7), text: text)
                    s.bodyBuild = build
                    s.settings.save(to: saved)
                    let next = launch(saved)
                    #expect(next.custom == s.custom && next.shownBuild == build)
                }
            }
        }
    }

    /// Text goes back to Auto: the key goes, and the next launch is Auto.
    @Test func autoTextRemovesItsKey() {
        let saved = FakeSettings()
        var s = launch(saved)
        s.custom.text = BodyColor(hue: 0, strength: 0, brightness: 100)
        s.settings.save(to: saved)
        #expect(saved.values["settings.customText"] != nil)
        s.custom.text = nil
        s.settings.save(to: saved)
        #expect(saved.values["settings.customText"] == nil && launch(saved).custom.text == nil)
    }

    /// Swift reads "nan" and "inf" as numbers: they are unknown too.
    @Test func aBadValueGivesItsDefault() {
        let start = CustomBody()
        #expect(launch(store(["settings.bodyBuild": "Gold"])).shownBuild == .invisible)
        #expect(launch(store(["settings.customShell": "Gold"])).custom.shell == start.shell)
        for bad in ["", "1,2", "1,2,3,4", "a,b,c", "nan,50,50", "10,inf,50", "10,50,-infinity", "10,,50"] {
            #expect(launch(store(["settings.customWheel": bad])).custom.wheel == start.wheel, "\(bad)")
            #expect(launch(store(["settings.customText": bad])).custom.text == nil, "\(bad)")
        }
    }

    @Test func aNumberOutOfRangeGoesToItsLimit() {
        let low = launch(store(["settings.customWheel": "-5,-1,-1"])).custom.wheel
        #expect(low == BodyColor(hue: 0, strength: 0, brightness: 0))
        let high = launch(store(["settings.customWheel": "10,101,900"])).custom.wheel
        #expect(high == BodyColor(hue: 10, strength: 100, brightness: 100))
        let hue = launch(store(["settings.customWheel": "360,50,50"])).custom.wheel.hue
        #expect(hue >= 0 && hue < 360)
    }

    // MARK: Who does not write

    /// With the switch off, and on the Mac: today's values, no new key, and no key is removed.
    @Test func theSwitchOffAndTheMacWriteNothingNew() {
        for (platform, on) in [(Platform.phone, false), (.mac, true), (.macStore, true)] {
            let saved = store(["settings.bodyBuild": "Silver", "settings.customShell": "Graphite"])
            launch(saved, platform, on: on).settings.save(to: saved)
            #expect(saved.values["settings.bodyBuild"] == "Silver" && saved.values["settings.customShell"] == "Graphite")
            let empty = FakeSettings()
            launch(empty, platform, on: on).settings.save(to: empty)
            #expect(Self.new.allSatisfy { empty.values[$0] == nil })
        }
        let old = store(["settings.wheelColor": "Red"])
        launch(old, on: false).settings.save(to: old)
        #expect(old.values["settings.wheelColor"] == "Red")
    }

    @Test func resetKeepsTheDevice() {
        var s = launch(FakeSettings())
        (s.bodyBuild, s.custom.shell) = (.custom, .silver)
        let before = s.custom
        send(&s, .reset)
        #expect(s.shownBuild == .custom && s.custom == before)
    }
}
