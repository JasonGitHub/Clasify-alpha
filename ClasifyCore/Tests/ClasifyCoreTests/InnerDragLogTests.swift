import Testing
@testable import ClasifyCore

/// #1248 (log only): the album strip's drag line, numbers only.
@Suite struct InnerDragLogTests {
    @Test func theLineCountsTheMovesAndTheirGaps() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLineCountsTheMovesAndTheirGaps") }

        var log = InnerDragLog(at: 10)
        for t in [10.008, 10.016, 10.024, 10.074, 10.082] { log.moved(at: t) }
        #expect(log.line(at: 10.1, liftSpeed: -640.4, fastAsked: true)
            == "inner drag: moves 5 in 100 ms (50 a second), longest gap 50 ms, gaps over 25 ms 1, fast rate asked yes, lift 640 pt/s")
        #expect(InnerDragLog(at: 5).line(at: 5, liftSpeed: 0, fastAsked: false)
            == "inner drag: moves 0 in 0 ms (0 a second), longest gap 0 ms, gaps over 25 ms 0, fast rate asked no, lift 0 pt/s")
    }
}
