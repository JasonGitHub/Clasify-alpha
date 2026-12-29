import Testing
@testable import ClasifyCore

/// CLA-414: a wheel step that reaches the store late counts at the time the finger made it.
@MainActor @Suite struct InputAgeTests {
    /// 5 quick steps, a rest of 0.12 s, then one more: the rest ends the streak (`WheelSpeed.gap`), so
    /// the last step moves 1 row. The steps before the rest came 20 ms late, the last one at once: with
    /// the time they came it would be a quick step, of 2 rows.
    private func rows(late: Double) -> Int {
        let rig = WheelClickRuleTests.Rig(.tracks(playlist: "applemusic:playlist:p"), .phone)
        let start = rig.clock.now
        for k in 0..<5 { send(rig, made: start + 0.05 * Double(k), late: late) }
        let before = rig.store.state.top.sel
        send(rig, made: start + 0.2 + 0.12, late: 0)
        #expect(InputAge.seconds == 0)
        return rig.store.state.top.sel - before
    }

    private func send(_ rig: WheelClickRuleTests.Rig, made: Double, late: Double) {
        rig.clock.now = made + late
        InputAge.with(late) { rig.store.send(.wheel(1)) }
    }

    @Test func aStepThatCameLateKeepsItsTime() {
        #expect(rows(late: 0) == 1)
        #expect(rows(late: 0.02) == 1)
    }

    /// The rule itself: with no age, the same arrivals are quick steps.
    @Test func withoutTheAgeTheListRunsFaster() {
        let rig = WheelClickRuleTests.Rig(.tracks(playlist: "applemusic:playlist:p"), .phone)
        for _ in 0..<5 { rig.clock.now += 0.05; rig.store.send(.wheel(1)) }
        let before = rig.store.state.top.sel
        rig.clock.now += 0.1
        rig.store.send(.wheel(1))
        #expect(rig.store.state.top.sel - before == 2)
    }

    /// Between two inputs the store's clock runs as before, and an age never goes back in time.
    @Test func theAgeEndsWithItsInput() {
        InputAge.with(0.5) {
            InputAge.with(-1) { #expect(InputAge.seconds == 0) }
            #expect(InputAge.seconds == 0.5)
        }
        #expect(InputAge.seconds == 0)
    }
}
