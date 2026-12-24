import Testing
@testable import ClasifyCore

/// CLA-308: Cover Flow's load decisions (`CoverFlowLoads`), as the phone's cover loader uses them.
@Suite struct CoverFlowLoadsTests {
    /// Cover Flow open at 50, with the drawn covers d0 to d2.
    func open(at sel: Int = 50) -> CoverFlowLoads {
        var f = CoverFlowLoads()
        let lines = f.look(sel: sel, drawn: { ["d0", "d1", "d2"] }, around: { ["d0", "d1", "d2", "L"] }, visible: { ["d0": "d0", "d1": "d1", "d2": "d2"] }, loading: 0, now: 1)
        #expect(lines.isEmpty)
        return f
    }

    @Test func closedItCountsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) closedItCountsNothing") }

        var f = CoverFlowLoads()
        #expect(!f.inVisit)
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 1)
        #expect(lines.isEmpty)  // never opened: no lines
        let ask = f.missed("d0", loading: false, wanted: false, now: 1)
        #expect(ask == .loadNow)  // the Mac, or Cover Flow closed: every cover loads
        f.diskLoad("d0", total: 0.02, disk: 0.01)
        #expect(f.visit.diskLoads.isEmpty)
    }

    @Test func atMostSixLineLoadsRunAndTheWayFollowsTheMiddle() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) atMostSixLineLoadsRunAndTheWayFollowsTheMiddle") }

        var f = open()
        f.setLine((0..<10).map { "c\($0)" }, idle: { _ in true })
        #expect(f.inLine("c9") && !f.inLine("x"))
        for i in 0..<6 {
            #expect(!f.lineFull)
            f.lineStarted("c\(i)")
        }
        #expect(f.lineFull && f.lineLoads("c5"))
        let ended = f.loadEnded("c0"), other = f.loadEnded("other")
        #expect(ended && !f.lineFull)
        #expect(!other)  // not the line's load
        #expect(f.way == 0)
        _ = f.look(sel: 49, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 2)
        #expect(f.way == -1 && f.sel == 49)
    }

    /// #1114 way A: a line load that fetches frees its disk read place; at most 6 disk reads and
    /// at most 16 line loads in all, so at most 16 fetches. The close lines get a fourth line with
    /// the most at once (counts only). With `fetchLimit` 6 the line is as before #1114.
    @Test func fetchesLeaveTheSixDiskReadsUpToSixteenLoads() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) fetchesLeaveTheSixDiskReadsUpToSixteenLoads") }

        var f = open()
        f.fetchLimit = CoverFlowLoads(phone: true).fetchLimit
        f.setLine((0..<30).map { "c\($0)" }, idle: { _ in true })
        for i in 0..<6 { f.lineStarted("c\(i)") }
        #expect(f.lineFull)  // 6 disk reads
        #expect(f.lineFetches("c0") && !f.lineFull)  // c0 was not on disk: it fetches now
        #expect(!f.lineFetches("c0") && !f.lineFetches("x"))  // once, and only the line's loads
        var started = 6
        while !f.lineFull {
            f.lineStarted("c\(started)")
            if started % 2 == 0 { _ = f.lineFetches("c\(started)") }
            started += 1
            for i in 1..<started where !f.lineFull { _ = f.lineFetches("c\(i)") }
        }
        #expect(started == CoverFlowLoads.fetchesInFlight && f.mostFetches <= 16 && f.mostReads <= 6)
        #expect(f.loadEnded("c0") && !f.lineFull)
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 3)
        #expect(lines.count == 4)
        #expect(lines[3].hasPrefix("cover flow line: most ") && lines[3].hasSuffix("disk reads at once (limit 6)"))
        #expect(lines[3].contains("fetches at once (limit 16)"))

        var old = open()  // the Mac's default
        old.setLine((0..<10).map { "c\($0)" }, idle: { _ in true })
        for i in 0..<6 { old.lineStarted("c\(i)"); _ = old.lineFetches("c\(i)") }
        #expect(old.lineFull)  // before #1114: 6 loads, fetching or not
    }

    /// #1114: Jason's yes was for the iPhone only. The phone's line runs up to 16 loads, the
    /// Mac's (and the default) stays at 6.
    @Test func theLimitOfSixteenIsThePhonesOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLimitOfSixteenIsThePhonesOnly") }

        #expect(CoverFlowLoads(phone: true).fetchLimit == 16)
        #expect(CoverFlowLoads(phone: false).fetchLimit == 6 && CoverFlowLoads().fetchLimit == 6)
        #expect(CoverFlowLoads.inFlight == 6 && CoverFlowLoads.fetchesInFlight == 16)
    }

    @Test func aDrawnCoverWaitsInTheLineOrLoadsNow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDrawnCoverWaitsInTheLineOrLoadsNow") }

        var f = open()
        f.setLine(["d0", "d1"], idle: { _ in true })
        let d0 = f.missed("d0", loading: false, wanted: true, now: 1), d2 = f.missed("d2", loading: false, wanted: true, now: 1)
        let d1 = f.missed("d1", loading: true, wanted: true, now: 1)
        #expect(d0 == .waitInLine)
        #expect(d2 == .loadNow)  // not in it, but wanted: it loads now
        #expect(d1 == .waitInLine)
        #expect(f.visit.line().contains("1 loading, 2 not started, 0 dropped before"))
        // Each cover counts once while it stays drawn.
        let again = f.missed("d0", loading: false, wanted: true, now: 2)
        #expect(again == .waitInLine)
        #expect(f.visit.line().contains("1 loading, 2 not started"))
    }

    @Test func aCoverThatWasInMemoryAndLeftCountsAsDropped() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverThatWasInMemoryAndLeftCountsAsDropped") }

        var f = open()
        f.shown("d0")
        _ = f.missed("d0", loading: false, wanted: true, now: 1)
        #expect(f.visit.line().contains("0 loading, 0 not started, 1 dropped before"))
    }

    @Test func aCoverDrawnEmptyCountsUntilItArrives() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverDrawnEmptyCountsUntilItArrives") }

        var f = open()
        _ = f.missed("d0", loading: false, wanted: true, now: 1)
        f.arrived("d0", now: 1.25)
        #expect(f.visit.line().contains("longest empty 250 ms"))
    }

    @Test func aWaitingCoverThatLeavesTheLineIsTakenOff() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aWaitingCoverThatLeavesTheLineIsTakenOff") }

        var f = open()
        f.setLine(["d0", "d1"], idle: { _ in true })
        _ = f.missed("d0", loading: false, wanted: true, now: 1)
        _ = f.missed("d1", loading: false, wanted: true, now: 1)
        f.lineStarted("d1")  // started: not taken off
        f.setLine(["c9"], idle: { _ in true })
        #expect(f.visit.line().contains("taken off the line 1"))
    }

    @Test func aMemoryWarningTakesTheRingOutOfTheLineUntilClose() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aMemoryWarningTakesTheRingOutOfTheLineUntilClose") }

        var f = open()
        f.setLine(["d0", "r1", "r2"], idle: { _ in true })
        f.memoryWarning(ring: ["r1", "r2"], idle: { _ in true })
        #expect(f.ringPaused && f.line == ["d0"])
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 3)
        #expect(lines.count == 3 && lines[0] == "cover flow: 0 moves, 0 covers drawn empty")
        #expect(!f.ringPaused && !f.inVisit && f.way == 0)
    }

    /// CLA-367: an album drawn with no cover ID (the notes) asks no load, so `missed` never sees
    /// it. The close line counts it on its own, once per stay in the drawn set.
    @Test func theCloseLineCountsTheAlbumsDrawnWithNoCoverID() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCloseLineCountsTheAlbumsDrawnWithNoCoverID") }

        var f = CoverFlowLoads()
        _ = f.look(sel: 0, drawn: { ["d0"] }, around: { ["d0"] }, visible: { ["d0": "d0"] }, noCover: { ["a", "b"] }, loading: 0, now: 0)
        _ = f.look(sel: 0, drawn: { ["d0"] }, around: { ["d0"] }, visible: { ["d0": "d0"] }, noCover: { ["a", "b"] }, loading: 0, now: 0.25)
        _ = f.look(sel: 1, drawn: { ["d0"] }, around: { ["d0"] }, visible: { ["d0": "d0"] }, noCover: { ["b"] }, loading: 0, now: 0.5)
        _ = f.look(sel: 0, drawn: { ["d0"] }, around: { ["d0"] }, visible: { ["d0": "d0"] }, noCover: { ["a", "b"] }, loading: 0, now: 0.75)
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 1)
        #expect(lines[0] == "cover flow: 2 moves, 0 covers drawn empty, no cover ID 3")  // "a" came back: counts again
    }

    @Test func theVisitCountsMovesAndLoadsAndCloseWritesTheLines() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theVisitCountsMovesAndLoadsAndCloseWritesTheLines") }

        var f = CoverFlowLoads()
        _ = f.look(sel: 10, drawn: { ["d0"] }, around: { ["d0", "L"] }, visible: { ["d0": "d0"] }, loading: 3, now: 0)  // 3 loads run as it opens
        _ = f.look(sel: 11, drawn: { ["d1"] }, around: { ["d1", "L"] }, visible: { ["d1": "d1"] }, loading: 0, now: 0.1)
        _ = f.look(sel: 12, drawn: { ["d1"] }, around: { ["d1", "L"] }, visible: { ["d1": "d1"] }, loading: 0, now: 0.2)
        f.started(loading: 5)
        f.diskLoad("d1", total: 0.03, disk: 0.01)
        f.diskLoad("d1", total: 0.03, disk: 0.01)
        _ = f.missed("d1", loading: false, wanted: true, now: 0.3)
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 1)
        #expect(lines[0] == "cover flow: 2 moves, 1 covers drawn empty")
        #expect(lines[1].contains("loads from disk: 2") && lines[1].contains("read again 1"))
        #expect(lines[1].contains("most waiting 5") && lines[1].hasSuffix("fastest 1 s 2 moves"))
    }

    // The stop log (12-17): what a person sees.

    @Test func aCoverBlankAtAStopCountsFromTheEndOfTheGlide() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverBlankAtAStopCountsFromTheEndOfTheGlide") }

        var f = open()  // opened at 1 s: at rest from 1.35 s
        _ = f.missed("d0", loading: false, wanted: true, now: 1.1)
        f.arrived("d0", now: 1.6)
        _ = f.missed("d1", loading: false, wanted: true, now: 1.1)
        f.arrived("d1", now: 1.3)  // came in during the glide: not blank at the stop
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 2)
        #expect(lines[2] == "cover flow at rest: 1 stops, 1 with a blank cover, 1 blank covers, longest blank 250 ms; "
                + "passed in a glide: 0 asked empty; jumps over 1 place: 0")
    }

    @Test func aCoverStillBlankWhenTheMiddleMovesOnCountsToTheMove() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverStillBlankWhenTheMiddleMovesOnCountsToTheMove") }

        var f = open()
        _ = f.missed("d0", loading: false, wanted: true, now: 1)
        _ = f.look(sel: 51, drawn: { ["d1", "d2", "d3"] }, around: { ["d1", "d2", "d3", "L"] }, visible: { ["d1": "d1", "d2": "d2", "d3": "d3"] }, loading: 0, now: 2)  // d0 leaves
        _ = f.look(sel: 52, drawn: { ["d2", "d3", "d4"] }, around: { ["d2", "d3", "d4", "L"] }, visible: { ["d2": "d2", "d3": "d3", "d4": "d4"] }, loading: 0, now: 2.1)  // too soon: no stop
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 3)
        #expect(lines[2].hasPrefix("cover flow at rest: 2 stops, 1 with a blank cover, 1 blank covers, longest blank 650 ms;"))
    }

    @Test func passedCoversAndJumpsAreCounted() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) passedCoversAndJumpsAreCounted") }

        var f = open()
        _ = f.missed("x", loading: false, wanted: true, now: 1.1)
        _ = f.missed("x", loading: false, wanted: true, now: 1.2)  // once until the middle moves
        _ = f.missed("d0", loading: false, wanted: true, now: 1.2)  // around the middle: not passed
        _ = f.missed("L", loading: false, wanted: true, now: 1.2)  // the middle's large cover (Codex on #967): not passed
        _ = f.look(sel: 73, drawn: { ["e0"] }, around: { ["e0", "L"] }, visible: { ["e0": "e0"] }, loading: 0, now: 1.3)  // a letter jump
        _ = f.missed("x", loading: false, wanted: true, now: 1.4)
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 1.5)
        #expect(lines[2].hasSuffix("passed in a glide: 2 asked empty; jumps over 1 place: 1"))
        #expect(lines[2].hasPrefix("cover flow at rest: 0 stops"))
    }

    @Test func aBlankCoverSevenPlacesOutIsClearAndDoesNotCount() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBlankCoverSevenPlacesOutIsClearAndDoesNotCount") }

        var f = CoverFlowLoads()
        _ = f.look(sel: 50, drawn: { ["d0", "edge"] }, around: { ["d0", "edge"] }, visible: { ["d0": "d0"] }, loading: 0, now: 1)
        _ = f.missed("edge", loading: false, wanted: true, now: 1.1)  // drawn, but clear at rest (Codex on #967)
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 2)
        #expect(lines[2].hasPrefix("cover flow at rest: 1 stops, 0 with a blank cover, 0 blank covers"))
        #expect(lines[0] == "cover flow: 0 moves, 1 covers drawn empty")  // the old count stays
    }

    @Test func aCoverTheStripOnlyGlidesPastStartsNoLoad() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverTheStripOnlyGlidesPastStartsNoLoad") }

        var f = open()
        f.setLine(["d0"], idle: { _ in true })
        let passed = f.missed("x", loading: false, wanted: false, now: 1)
        let line = f.missed("d0", loading: false, wanted: false, now: 1)
        let kept = f.missed("p", loading: false, wanted: true, now: 1)  // the playing song's
        #expect(passed == .leave && line == .waitInLine && kept == .loadNow)
        _ = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 2)
        let closed = f.missed("x", loading: false, wanted: false, now: 3)
        #expect(closed == .loadNow)  // Cover Flow closed: as before
    }

    @Test func aLargeCoverThatShowsEndsItsAlbumsBlank() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLargeCoverThatShowsEndsItsAlbumsBlank") }

        var f = CoverFlowLoads()
        let visible = ["s": "s", "L": "s"]  // the middle album: small "s", large "L"
        _ = f.look(sel: 50, drawn: { ["s"] }, around: { ["s", "L"] }, visible: { visible }, loading: 0, now: 1)
        _ = f.missed("s", loading: false, wanted: true, now: 1.1)
        f.arrived("L", now: 1.2)  // before the stop: no blank at it (Codex on #967)
        _ = f.look(sel: 50, drawn: { ["s"] }, around: { ["s", "L"] }, visible: { visible }, loading: 0, now: 1.25)  // the 250 ms tick
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 2)
        #expect(lines[2].hasPrefix("cover flow at rest: 1 stops, 0 with a blank cover, 0 blank covers"))
        #expect(lines[0] == "cover flow: 0 moves, 1 covers drawn empty")  // the old count stays
    }

    // MARK: Jason's build 122 log (CTO 12-18): the measures count what the eye sees

    /// A cover drawn with its soft copy (part 1) shows a picture: it is not "drawn empty", and
    /// its time does not count as empty; the close line counts it apart.
    @Test func aCoverWithItsSoftCopyIsNotDrawnEmpty() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverWithItsSoftCopyIsNotDrawnEmpty") }

        var f = open()
        _ = f.missed("d0", loading: false, wanted: true, soft: true, now: 1)
        _ = f.missed("d1", loading: false, wanted: true, now: 1)
        f.arrived("d0", now: 3)
        f.arrived("d1", now: 1.1)
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 4)
        #expect(lines[0] == "cover flow: 0 moves, 1 covers drawn empty, 1 with a soft copy")
        #expect(lines[1].contains("0 loading, 1 not started, 0 dropped before, longest empty 100 ms"))
    }

    /// A cover passed in a glide with its soft copy shows a picture: counted apart.
    @Test func aPassedCoverWithItsSoftCopyIsCountedApart() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPassedCoverWithItsSoftCopyIsCountedApart") }

        var f = open()
        _ = f.look(sel: 51, drawn: { ["d0"] }, around: { ["d0"] }, visible: { ["d0": "d0"] }, loading: 0, now: 1.1)
        _ = f.missed("x", loading: false, wanted: false, soft: true, now: 1.1)
        _ = f.missed("y", loading: false, wanted: false, now: 1.1)
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 2)
        #expect(lines[2].contains("passed in a glide: 1 asked empty, 1 with a soft copy;"))
    }

    /// Build 122: "longest empty 45046 ms" counted the time a cover was off screen. A cover that
    /// leaves the drawn covers ends its empty time there; back later, a new empty time starts.
    @Test func emptyTimeCountsOnlyWhileTheCoverIsOnScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) emptyTimeCountsOnlyWhileTheCoverIsOnScreen") }

        var f = CoverFlowLoads()
        _ = f.look(sel: 50, drawn: { ["d0"] }, around: { ["d0"] }, visible: { ["d0": "d0"] }, loading: 0, now: 1)
        _ = f.missed("d0", loading: false, wanted: true, now: 1)
        _ = f.look(sel: 200, drawn: { ["x"] }, around: { ["x"] }, visible: { ["x": "x"] }, loading: 0, now: 1.2)
        _ = f.look(sel: 50, drawn: { ["d0"] }, around: { ["d0"] }, visible: { ["d0": "d0"] }, loading: 0, now: 46)
        _ = f.missed("d0", loading: false, wanted: true, now: 46)
        f.arrived("d0", now: 46.046)
        #expect(f.visit.line().contains("longest empty 200 ms"))
        #expect(f.visit.line().contains("0 loading, 2 not started"))
    }

    /// Codex on #997: a soft copy that comes after the first empty draw ends the empty time
    /// there, and the blank at the stop too: a picture shows from then on.
    @Test func aSoftCopyThatComesLaterEndsTheEmptyTime() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSoftCopyThatComesLaterEndsTheEmptyTime") }

        var f = CoverFlowLoads()
        _ = f.look(sel: 50, drawn: { ["d0"] }, around: { ["d0"] }, visible: { ["d0": "d0"] }, loading: 0, now: 0)
        _ = f.missed("d0", loading: false, wanted: true, now: 0)
        _ = f.missed("d0", loading: false, wanted: true, soft: true, now: 0.1)
        f.arrived("d0", now: 10)
        let lines = f.look(sel: nil, drawn: { [] }, around: { [] }, visible: { [:] }, loading: 0, now: 11)
        #expect(lines[1].contains("longest empty 100 ms"))
        #expect(lines[2].hasPrefix("cover flow at rest: 1 stops, 0 with a blank cover, 0 blank covers, longest blank 0 ms"))
    }
}
