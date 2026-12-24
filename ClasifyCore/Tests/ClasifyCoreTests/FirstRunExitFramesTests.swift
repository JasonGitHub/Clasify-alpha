import Testing
@testable import ClasifyCore

/// Build 140 (log only): the exit fade's frames and the ones where a card drew empty. Counts only.
@Test func theExitFramesLineCountsTheFramesWithAnEmptyCard() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theExitFramesLineCountsTheFramesWithAnEmptyCard") }

    var e = FirstRunExitFrames()
    e.frame(at: 1.000, emptyCards: 0)
    e.frame(at: 1.016, emptyCards: 3)
    e.frame(at: 1.016, emptyCards: 5)  // the same frame again: counted once, its most kept
    e.frame(at: 1.033, emptyCards: 0)
    e.frame(at: 1.050, emptyCards: 1)
    #expect(e.end() == "first run exit frames: 4 drawn, 2 with a card empty (most 5 cards)")
    #expect(e.end() == nil)  // once
    e.frame(at: 1.066, emptyCards: 2)  // after the line: not counted
    var clean = FirstRunExitFrames()
    clean.frame(at: 2, emptyCards: 0); clean.frame(at: 2.016, emptyCards: 0)
    #expect(clean.end() == "first run exit frames: 2 drawn, 0 with a card empty (most 0 cards)")
    var one = FirstRunExitFrames()
    one.frame(at: 3, emptyCards: 1)
    #expect(one.end() == "first run exit frames: 1 drawn, 1 with a card empty (most 1 card)")
}
