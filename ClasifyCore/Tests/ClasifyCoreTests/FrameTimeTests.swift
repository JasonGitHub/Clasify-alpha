import Testing
@testable import ClasifyCore

/// Root fix of the 60 Hz fault (build 140): a body run that no tick caused draws the place of the
/// frame it shows in.
@Suite struct FrameTimeTests {
    let p = 1.0 / 60

    @Test func aRunBetweenTwoTicksTakesTheNextFramesTime() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRunBetweenTwoTicksTakesTheNextFramesTime") }

        #expect(abs(FrameTime.next(now: 1.005, lastTarget: 1.0, period: p) - (1.0 + p)) < 1e-9)
    }

    @Test func aRunForTheTicksOwnFrameTakesTheTicksTime() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRunForTheTicksOwnFrameTakesTheTicksTime") }

        #expect(FrameTime.next(now: 0.99, lastTarget: 1.0, period: p) == 1.0)  // the tick's body run
        #expect(FrameTime.next(now: 1.0, lastTarget: 1.0, period: p) == 1.0)
    }

    @Test func aRunAfterDroppedTicksStaysOnTheFrameGrid() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRunAfterDroppedTicksStaysOnTheFrameGrid") }

        #expect(abs(FrameTime.next(now: 1.0 + 2.5 * p, lastTarget: 1.0, period: p) - (1.0 + 3 * p)) < 1e-9)
    }

    @Test func noTickYetTakesNow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noTickYetTakesNow") }

        #expect(FrameTime.next(now: 3, lastTarget: nil, period: nil) == 3)
    }

    /// CTO point 2: no frame time (0, negative, not a number) gives a finite time, never before the
    /// last tick's.
    @Test func noFrameTimeStaysFiniteAndNeverGoesBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noFrameTimeStaysFiniteAndNeverGoesBack") }

        for period in [0, -p, .nan, .infinity] {
            let t = FrameTime.next(now: 1.005, lastTarget: 1.0, period: period)
            #expect(t.isFinite && t == 1.005)
            #expect(FrameTime.next(now: 0.99, lastTarget: 1.0, period: period) == 1.0)
        }
    }

    /// CTO point 2: a stale last tick (the link stopped, the app came back) gives the time now:
    /// no old frame grid, no jump to an old place.
    @Test func aStaleTickTakesNow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStaleTickTakesNow") }

        #expect(FrameTime.next(now: 5.0, lastTarget: 1.0, period: p) == 5.0)
        #expect(FrameTime.next(now: 1.0 + FrameTime.stale + 0.01, lastTarget: 1.0, period: p) == 1.0 + FrameTime.stale + 0.01)
    }
}
