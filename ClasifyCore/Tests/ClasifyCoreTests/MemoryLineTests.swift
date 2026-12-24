import Testing
@testable import ClasifyCore

/// Play log: the iPhone's memory line.
@Suite struct MemoryLineTests {
    @Test func aLineHasEveryValueInWholeMegabytes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLineHasEveryValueInWholeMegabytes") }

        #expect(MemoryLine.line(footprint: 212 * 1_048_576 + 600_000, available: 1480 * 1_048_576, held: 24, loading: 3,
                                why: MemoryLine.coverFlowClose)
            == "memory: app 213 MB, free before limit 1480 MB, covers held 24, loading 3, why cover flow close")
    }

    /// No reading: "-". iOS gives 0 from `os_proc_available_memory` when it has no limit to report.
    @Test func noReadingShowsADash() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noReadingShowsADash") }

        #expect(MemoryLine.line(footprint: nil, available: 0, held: 0, loading: 0, why: MemoryLine.memoryWarning)
            == "memory: app - MB, free before limit - MB, covers held 0, loading 0, why memory warning")
    }

    @Test func theWhyNames() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWhyNames") }

        #expect(MemoryLine.battery("5 min") == "battery 5 min")
        #expect(MemoryLine.battery("app background") == "battery app background")
        #expect(MemoryLine.line(footprint: 1_048_576, available: 3 * 1_048_576 / 2, held: 1, loading: 0,
                                why: MemoryLine.battery("app background"))
            == "memory: app 1 MB, free before limit 2 MB, covers held 1, loading 0, why battery app background")
    }
}
