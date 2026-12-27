import Testing

@testable import ClasifySkins

/// CLA-405: the frame test's line that says what the main thread did in a gap between two frames.
struct K3DMainPhasesTests {
    @Test func aGapNamesEachPhaseAndTheLongestPart() {
        var phases = K3DMainPhases()
        phases.enter(.asleep, at: 10.000, cpu: 1.000)
        phases.enter(.woke, at: 10.020, cpu: 1.000)
        phases.enter(.display, at: 10.030, cpu: 1.008)
        phases.enter(.asleep, at: 10.150, cpu: 1.018)
        #expect(
            phases.line(from: 10.010, to: 10.160, cpu: 1.018)
                == "mainDid gap=150 asleep=20/0 woke=10/8 sources=0/0 display=120/10 event=0/0 longest=display at=20 ms=120 cpu=10")
    }

    /// The part still running at the gap's end counts up to it, and a part before the gap does not.
    @Test func theRunningPartCounts() {
        var phases = K3DMainPhases()
        phases.enter(.sources, at: 1.0, cpu: 0)
        phases.enter(.woke, at: 2.0, cpu: 0.5)
        #expect(
            phases.line(from: 2.0, to: 2.2, cpu: 0.6)
                == "mainDid gap=200 asleep=0/0 woke=200/100 sources=0/0 display=0/0 event=0/0 longest=woke at=0 ms=200 cpu=100")
    }

    @Test func withNoStepsItSaysNone() {
        #expect(
            K3DMainPhases().line(from: 0, to: 0.1, cpu: 0)
                == "mainDid gap=100 asleep=0/0 woke=0/0 sources=0/0 display=0/0 event=0/0 longest=none")
    }

    /// It never grows without end, and the newest parts stay.
    @Test func itKeepsTheNewestParts() {
        var phases = K3DMainPhases()
        for i in 0..<(5 * K3DMainPhases.kept) { phases.enter(i % 2 == 0 ? .woke : .asleep, at: Double(i), cpu: 0) }
        let end = Double(5 * K3DMainPhases.kept)
        #expect(phases.line(from: end - 2, to: end, cpu: 0).contains("asleep=1000/0 woke=1000/0"))
    }
}
