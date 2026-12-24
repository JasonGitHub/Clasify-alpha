import Testing
@testable import ClasifyCore

/// CLA-308: the small covers the phone reads ahead around Cover Flow's middle
/// (`coverFlowPreload`), so a fast spin finds them in memory.
@Suite struct CoverFlowPreloadTests {
    /// Cover Flow open on 100 albums, "A000" to "A099" in that order; album i has cover "c<i>".
    func hundred() -> AppState {
        var s = withCoverFlow((0..<100).map { "A" + ($0 < 10 ? "00" : "0") + "\($0)" })
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            var t = t
            t.coverID = "c\(i)"
            return t
        }
        send(&s, .select, now: 150)
        return s
    }

    @Test func theCoversAheadComeFirstAndThoseBehindCountTwiceAsFar() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCoversAheadComeFirstAndThoseBehindCountTwiceAsFar") }

        var s = hundred()
        #expect(s.top.screen == .coverFlow)
        s.top.sel = 50
        #expect(s.coverFlowPreload(near: 3, ahead: 1) == ["c50", "c51", "c52", "c49", "c53", "c48", "c47"])
        #expect(s.coverFlowPreload(near: 3, ahead: -1) == ["c50", "c49", "c48", "c51", "c47", "c52", "c53"])
        let ring = s.coverFlowPreload(near: 30, ahead: 1)
        #expect(ring.count == 61 && Set(ring).count == 61)  // each cover once
        // All 30 ahead are asked for before the 16th behind.
        #expect(Array(ring.suffix(15)) == (20...34).reversed().map { "c\($0)" })
    }

    @Test func withNoSpinBothSidesTakeTurnsLaterFirst() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withNoSpinBothSidesTakeTurnsLaterFirst") }

        var s = hundred()
        s.top.sel = 50
        #expect(s.coverFlowPreload(near: 2, ahead: 0) == ["c50", "c51", "c49", "c52", "c48"])
    }

    @Test func theEndsGiveOnlyTheAlbumsThatExist() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theEndsGiveOnlyTheAlbumsThatExist") }

        var s = hundred()
        s.top.sel = 0
        #expect(s.coverFlowPreload(near: 2, ahead: -1) == ["c0", "c1", "c2"])
        s.top.sel = 99
        #expect(s.coverFlowPreload(near: 2, ahead: 0) == ["c99", "c98", "c97"])
    }

    @Test func nothingWhenCoverFlowIsClosedOrTheRingIsOff() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nothingWhenCoverFlowIsClosedOrTheRingIsOff") }

        var s = hundred()
        #expect(s.coverFlowPreload(near: 0, ahead: 1).isEmpty)  // the Mac: no ring
        send(&s, .menu, now: 151)
        #expect(s.coverFlowPreload(near: 30, ahead: 1).isEmpty)
        #expect(AppState.coverFlowPreloadNear == 30)
    }

    /// A fast spin, 3 albums a step: each cover that comes into the drawn 7 ahead was already
    /// in the step before's list, within the first 21 (the drawn 15 and the 6 loads in flight).
    @Test func aFastSpinAsksForEachCoverBeforeItIsDrawn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFastSpinAsksForEachCoverBeforeItIsDrawn") }

        var s = hundred()
        s.top.sel = 10
        var drawn = s.coverFlowCovers(large: false)
        var asked = s.coverFlowPreload(near: AppState.coverFlowPreloadNear, ahead: 1)
        for _ in 0..<20 {
            s.top.sel += 3
            let now = s.coverFlowCovers(large: false)
            for id in now.subtracting(drawn) {
                let place = asked.firstIndex(of: id) ?? .max
                #expect(place < 21, "\(id) at \(place)")
            }
            drawn = now
            asked = s.coverFlowPreload(near: AppState.coverFlowPreloadNear, ahead: 1)
        }
        #expect(s.top.sel == 70)
    }
}
