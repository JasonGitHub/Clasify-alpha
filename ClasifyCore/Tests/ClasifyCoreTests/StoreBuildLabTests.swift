import Testing
@testable import ClasifyCore

/// The store build (Jason 23:57 JST 12-19): with the lab gate off, no hidden Click lab switch has
/// an effect, also when it is stored. With the gate on, each acts as before.
@Suite struct StoreBuildLabTests {
    @MainActor private func phoneStore(saved: FakeSettings, labs: Bool) -> Store {
        Store(player: FakePlayer(), library: FakeLibrary(), state: AppState(),
              env: Dependencies(now: { 0 }, random: { _ in 0 }), settings: saved, platform: .phone, labs: labs)
    }

    @MainActor @Test func theStoreBuildIgnoresAStoredClickLab() {
        let saved = FakeSettings()
        saved.values["clicklab.on"] = "true"
        let store = phoneStore(saved: saved, labs: false)
        #expect(!store.state.labsAllowed)
        #expect(!store.state.features.clickLab)
        #expect(!store.state.clickLab)
    }

    @MainActor @Test func aTestBuildKeepsTheStoredClickLab() {
        let saved = FakeSettings()
        saved.values["clicklab.on"] = "true"
        let store = phoneStore(saved: saved, labs: true)
        #expect(store.state.features.clickLab && store.state.clickLab)
    }

    @Test func sevenPressesOnAboutDoNothingInTheStoreBuild() {
        var s = ClickLabSwitchTests().phoneAbout()
        s.labsAllowed = false
        ClickLabSwitchTests().press(&s, 7, from: 1002)
        #expect(!s.clickLab && s.toast.isEmpty && s.aboutPresses.isEmpty)
        ClickLabSwitchTests().press(&s, 7, from: 1010)
        #expect(!s.clickLab && s.toast.isEmpty)
    }

    /// CTO on #1105: a reset makes a new state; the store build's gate stays over it.
    @Test func theGateStaysOverAReset() {
        var s = ClickLabSwitchTests().phoneAbout()
        s.labsAllowed = false
        send(&s, .reset)
        #expect(!s.labsAllowed && !s.features.clickLab)
        s = ClickLabSwitchTests().phoneAbout()
        s.labsAllowed = false
        send(&s, .reset)
        s.stack = ClickLabSwitchTests().phoneAbout().stack  // About again, gate as after the reset
        ClickLabSwitchTests().press(&s, 7, from: 1002)
        #expect(!s.clickLab && s.toast.isEmpty && !s.settings.clickLab)
    }

    @Test func theStoreBuildIgnoresTheStoredPhoneSwitches() {
        let store = LabSwitches(allowed: false)
        #expect(!store.clock60(stored: true) && !store.movesOff(stored: true))
        #expect(!store.clock60(stored: false) && !store.movesOff(stored: false))
    }

    @Test func aTestBuildPassesTheStoredPhoneSwitchesThrough() {
        let test = LabSwitches(allowed: true)
        #expect(test.clock60(stored: true) && test.movesOff(stored: true))
        #expect(!test.clock60(stored: false) && !test.movesOff(stored: false))
    }
}
