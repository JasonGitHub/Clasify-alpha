import Testing
@testable import ClasifyCore

/// Jason 👍 11:27 JST 12-19 (log only): on build 135, in a fast spin the wheel's taps fall
/// behind the clicks, and after 10-20 s of fast back-and-forth spinning the taps stop while the
/// clicks go on. `HapticsTurnLog` counts each touch of the wheel and gives one line at the lift,
/// and one line when the app changes phase. Suspects to prove or kill (forum reports): iOS drops
/// taps above about 32 a second; the haptic engine fails after about 15 s of nonstop taps.
@Suite struct HapticsTurnLogTests {
    /// 10 steps 10 ms apart: the 15 ms gap lets every second tap through.
    @Test func aTurnLineCountsStepsClicksTapsAndTheGap() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTurnLineCountsStepsClicksTapsAndTheGap") }

        var log = HapticsTurnLog()
        log.down(at: 100)
        for i in 0..<10 {
            let t = 100.1 + Double(i) * 0.010
            log.step(at: t, clicked: true)
            log.tap(at: t, played: i % 2 == 0)
        }
        #expect(log.lift(at: 100.3, level: .light, uptime: 120)
            == "haptics turn: level Light, steps 10, clicks 10, taps asked 10, played 5, skipped by gap 5, fastest step gap 10 ms, generator selection, most taps in 1 s 5, seconds over 30 taps 0, nonstop taps 0.08 s, outside a touch 0, app up 120 s")
    }

    @Test func noTapsAtOffAndTheGeneratorFollowsTheLevel() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noTapsAtOffAndTheGeneratorFollowsTheLevel") }

        var log = HapticsTurnLog()
        log.down(at: 0)
        log.step(at: 0.1, clicked: false)
        log.step(at: 0.2, clicked: false)
        let line = log.lift(at: 0.3, level: .off, uptime: 5)
        #expect(line?.contains("level Off, steps 2, clicks 0, taps asked 0, played 0, skipped by gap 0, fastest step gap 100 ms, generator none") == true)
        #expect(HapticsTurnLog.generator(.light) == "selection")
        #expect(HapticsTurnLog.generator(.medium) == "rigid")
        #expect(HapticsTurnLog.generator(.strong) == "rigid")
    }

    /// A press: no steps, no line.
    @Test func aTouchWithNoStepsGivesNoLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTouchWithNoStepsGivesNoLine") }

        var log = HapticsTurnLog()
        log.down(at: 0)
        #expect(log.lift(at: 0.2, level: .light, uptime: 1) == nil)
    }

    /// The ~32 a second limit: 40 taps in one second shows as 40, and that second counts.
    @Test func mostTapsInOneSecondAndTheSecondsOver30() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) mostTapsInOneSecondAndTheSecondsOver30") }

        var log = HapticsTurnLog()
        log.down(at: 0)
        for i in 0..<40 { log.step(at: Double(i) * 0.025, clicked: true); log.tap(at: Double(i) * 0.025, played: true) }  // 40 in 1 s
        for i in 0..<20 { let t = 1.0 + Double(i) * 0.05; log.step(at: t, clicked: true); log.tap(at: t, played: true) }  // 20 in the next
        let line = log.lift(at: 2.1, level: .light, uptime: 10) ?? ""
        #expect(line.contains("most taps in 1 s 40,"))
        #expect(line.contains("seconds over 30 taps 1,"))
    }

    /// The ~15 s suspect: nonstop taps go on across touches while no gap of 0.5 s comes; a
    /// longer pause starts the count again.
    @Test func nonstopTapsCountAcrossTouchesUntilAPause() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nonstopTapsCountAcrossTouchesUntilAPause") }

        var log = HapticsTurnLog()
        var t = 0.0
        for _ in 0..<3 {  // 3 touches of 4 s, 0.2 s between them
            log.down(at: t)
            for _ in 0..<80 { log.step(at: t, clicked: true); log.tap(at: t, played: true); t += 0.05 }
            _ = log.lift(at: t, level: .light, uptime: t)
            t += 0.2
        }
        log.down(at: t)
        log.step(at: t, clicked: true); log.tap(at: t, played: true)
        #expect(log.lift(at: t + 0.1, level: .light, uptime: t)?.contains("nonstop taps 12.60 s,") == true)
        t += 1.0  // a pause
        log.down(at: t)
        log.step(at: t, clicked: true); log.tap(at: t, played: true)
        log.step(at: t + 0.05, clicked: true); log.tap(at: t + 0.05, played: true)
        #expect(log.lift(at: t + 0.1, level: .light, uptime: t)?.contains("nonstop taps 0.05 s,") == true)
    }

    /// A Cover Flow coast ticks after the lift: those taps are counted in the next line.
    @Test func tapsAfterTheLiftGoInTheNextLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tapsAfterTheLiftGoInTheNextLine") }

        var log = HapticsTurnLog()
        log.down(at: 0)
        log.step(at: 0.1, clicked: true); log.tap(at: 0.1, played: true)
        _ = log.lift(at: 0.2, level: .light, uptime: 1)
        log.step(at: 0.3, clicked: true); log.tap(at: 0.3, played: true)
        log.step(at: 0.4, clicked: true); log.tap(at: 0.4, played: true)
        log.down(at: 2)
        log.step(at: 2.1, clicked: true); log.tap(at: 2.1, played: true)
        #expect(log.lift(at: 2.2, level: .light, uptime: 3)?.contains("outside a touch 2,") == true)
    }

    /// The app's phase line: taps since start and since the app was last active.
    @Test func thePhaseLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhaseLine") }

        var log = HapticsTurnLog()
        _ = log.phase("active", at: 0, level: .medium, firmerMade: true, uptime: 1)
        log.down(at: 1)
        for i in 0..<3 { log.step(at: 1 + Double(i) * 0.1, clicked: true); log.tap(at: 1 + Double(i) * 0.1, played: true) }
        _ = log.lift(at: 2, level: .medium, uptime: 2)
        #expect(log.phase("background", at: 3, level: .medium, firmerMade: true, uptime: 3)
            == "haptics app: background, level Medium, taps since start 3, since active 3, nonstop taps 0.20 s, firmer generators made yes, app up 3 s")
        #expect(log.phase("active", at: 9, level: .medium, firmerMade: true, uptime: 9).contains("since active 0,"))
    }

    /// No names, IDs or song data: the lines are counts only, never private.
    @Test func theLinesAreNotPrivate() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLinesAreNotPrivate") }

        #expect(!PlayLog.carriesNames("haptics turn: level Light, steps 1"))
        #expect(!PlayLog.carriesNames("haptics app: active, level Light"))
    }
}
