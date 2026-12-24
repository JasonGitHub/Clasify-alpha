import Testing
@testable import ClasifyCore

/// Set 139 fault 1 (log only): one line as the first run's exit ends, with its cover loads and the
/// covers loaded more than once (the fault: should be 0). Counts only.
@Test func theExitLineCountsItsLoadsAndTheRepeats() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theExitLineCountsItsLoadsAndTheRepeats") }

    var e = FirstRunExitLoads()
    e.started("x")  // before the exit: not counted
    #expect(e.exit(false) == nil)
    #expect(e.exit(true) == nil)
    e.started("a"); e.started("b"); e.started("a"); e.started("a")
    #expect(e.exit(true) == nil)  // still runs
    #expect(e.exit(false) == "first run exit: 4 cover loads, 1 loaded more than once (most 3 times)")
    #expect(e.exit(false) == nil)  // once
    e.started("c")  // after the exit: not counted
    #expect(e.exit(true) == nil)
    #expect(e.exit(false) == "first run exit: 0 cover loads, 0 loaded more than once")
    _ = e.exit(true); e.started("d")
    #expect(e.exit(false) == "first run exit: 1 cover load, 0 loaded more than once")
}
