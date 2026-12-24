import Testing
@testable import ClasifyCore

/// CLA-308 (log only): the Cover Flow visit line that tells why covers on disk draw empty.
struct CoverFlowVisitLogTests {
    @Test func anEmptyVisitWritesZeros() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEmptyVisitWritesZeros") }

        #expect(CoverFlowVisitLog().line() == "cover flow: empty draws: 0 loading, 0 not started, 0 dropped before, "
            + "longest empty 0 ms; loads from disk: 0, median 0 ms, max 0 ms, disk part median 0 ms; read again 0; "
            + "most waiting 0; taken off the line 0; fastest 1 s 0 moves")
    }

    @Test func theLineCountsEachPart() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLineCountsEachPart") }

        var log = CoverFlowVisitLog()
        log.miss(.loading); log.miss(.loading); log.miss(.notStarted); log.miss(.dropped)
        log.emptyEnded(after: 0.120); log.emptyEnded(after: 0.340); log.emptyEnded(after: 0.050)
        log.diskLoad("a", total: 0.010, disk: 0.004)
        log.diskLoad("b", total: 0.030, disk: 0.020)
        log.diskLoad("a", total: 0.900, disk: 0.800)  // the same cover again
        log.waiting(3); log.waiting(24); log.waiting(5)
        log.tookOff(2); log.tookOff(1)
        #expect(log.line() == "cover flow: empty draws: 2 loading, 1 not started, 1 dropped before, "
            + "longest empty 340 ms; loads from disk: 3, median 30 ms, max 900 ms, disk part median 20 ms; read again 1; "
            + "most waiting 24; taken off the line 3; fastest 1 s 0 moves")
    }

    @Test func fastestCountsTheMostMovesInOneSecond() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) fastestCountsTheMostMovesInOneSecond") }

        var log = CoverFlowVisitLog()
        for t in [0.0, 0.1, 0.2, 2.0, 2.1, 2.2, 2.3, 2.95, 4.0] { log.moved(at: t) }
        #expect(log.fastest == 5)  // 2.0 ... 2.95
    }

    @Test func theMedianOfAnEvenCountIsTheMiddleTwo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMedianOfAnEvenCountIsTheMiddleTwo") }

        #expect(CoverFlowVisitLog.median([4, 1, 3, 2]) == 2.5)
        #expect(CoverFlowVisitLog.median([]) == 0)
    }
}
