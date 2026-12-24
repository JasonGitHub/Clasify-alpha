import Testing
@testable import ClasifyCore

/// CLA-308 (plan 2, step 2): the order of the phone's Cover Flow loads (`coverFlowLoadOrder`).
@Suite struct CoverFlowLoadOrderTests {
    /// Cover Flow open on 100 albums, "A000" to "A099" in that order; album i has the small
    /// cover "c<i>" and the large cover "L<i>".
    func hundred() -> AppState {
        var s = withCoverFlow((0..<100).map { "A" + ($0 < 10 ? "00" : "0") + "\($0)" })
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            var t = t
            t.coverID = "c\(i)"
            t.largeCoverID = "L\(i)"
            return t
        }
        send(&s, .select, now: 150)
        return s
    }

    /// Plan 3 PR 3 (Codex on #1130): with `sel` ahead of where the strip shows (the thumb's
    /// follow, a drag), every Cover Flow cover in use is in the line, so the loader's beat starts
    /// none of them outside the line's limit. The drawn ones the order around `sel` lacks come
    /// right after its large covers, nearest to the shown place first, before the ring.
    @Test func coversDrawnAwayFromSelJoinTheLineBeforeTheRing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coversDrawnAwayFromSelJoinTheLineBeforeTheRing") }

        var s = hundred()
        s.top.sel = 50
        s.flowGesture = .drag(start: 47.4, travel: 0)  // shows 47.4: sel is 2.6 places ahead
        for near in [30, 0] {
            let order = s.coverFlowLoadOrder(near: near, ahead: 1, now: 200)
            let line = Set(order)
            #expect(order.count == line.count)  // each cover once
            let inUse = s.coversInUse(large: true, now: 200).subtracting(s.coversInUse(large: true, now: 200, flowFrame: nil))
            #expect(inUse.isSubset(of: line))
            #expect(inUse.contains("L45") && inUse.contains("c40"))  // around 47, not around 50
            // Right after sel's own large covers (the first 20 as before), large first, nearest first.
            #expect(Array(order[0..<20]) == s.coverFlowLoadOrder(near: 0, ahead: 1).prefix(20).map { $0 })
            #expect(Array(order[20..<23]) == ["L47", "L46", "L45"])
            #expect(order.firstIndex(of: "c40")! < 30)
        }
        // At rest: the same order as before.
        s.flowGesture = nil
        #expect(s.coverFlowLoadOrder(near: 30, ahead: 1, now: 200) == s.coverFlowLoadOrder(near: 30, ahead: 1))
    }

    @Test func theMiddlesLargeCoverComesFirstThenTheDrawnSmallOnesThenTheOtherLargeOnesThenTheRing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMiddlesLargeCoverComesFirstThenTheDrawnSmallOnesThenTheOtherLargeOnesThenTheRing") }

        var s = hundred()
        #expect(s.top.screen == .coverFlow)
        s.top.sel = 50
        let order = s.coverFlowLoadOrder(near: 30, ahead: 1)
        let drawn = s.coverFlowPreload(near: AppState.coverFlowSmallNear, ahead: 1)
        #expect(order.first == "L50")  // CTO 12-17: the cover where the strip stops, sharp first
        #expect(Array(order[1..<16]) == drawn)
        #expect(Set(drawn) == s.coverFlowCovers(large: false))
        #expect(Array(order[16..<20]) == ["L51", "L49", "L52", "L48"])
        let ring = s.coverFlowPreload(near: 30, ahead: 1)
        #expect(Array(order.dropFirst(20)) == ring.filter { !drawn.contains($0) })
        #expect(order.count == 66 && Set(order).count == 66)  // each cover once
    }

    @Test func theLargeCoversFollowTheWayOfTheSpin() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLargeCoversFollowTheWayOfTheSpin") }

        var s = hundred()
        s.top.sel = 50
        let order = s.coverFlowLoadOrder(near: 30, ahead: -1)
        #expect([order[0]] + order[16..<20] == ["L50", "L49", "L51", "L48", "L52"])
        #expect(order[1] == "c50")
    }

    @Test func withNoRingOnlyTheDrawnCoversLoad() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withNoRingOnlyTheDrawnCoversLoad") }

        var s = hundred()
        s.top.sel = 50
        let order = s.coverFlowLoadOrder(near: 0, ahead: 1)  // after a memory warning
        #expect(order.count == 20)
        #expect(Set(order) == s.coverFlowCovers(large: true))
    }

    @Test func theEndsGiveOnlyTheAlbumsThatExist() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theEndsGiveOnlyTheAlbumsThatExist") }

        var s = hundred()
        s.top.sel = 0
        let order = s.coverFlowLoadOrder(near: 30, ahead: -1)
        #expect(order[0] == "L0" && Array(order[9..<11]) == ["L1", "L2"])  // 8 drawn small covers at the start
        #expect(order.count == 8 + 3 + 23)
    }

    @Test func nothingWhenCoverFlowIsClosed() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nothingWhenCoverFlowIsClosed") }

        var s = hundred()
        send(&s, .menu, now: 151)
        #expect(s.coverFlowLoadOrder(near: 30, ahead: 1).isEmpty)
    }

    @Test func theVisibleCoversLeaveOutTheClearOnesSevenPlacesOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theVisibleCoversLeaveOutTheClearOnesSevenPlacesOut") }

        var s = hundred()
        s.top.sel = 50
        let visible = s.coverFlowVisibleCovers
        #expect(Set(visible.values) == Set((44...56).map { "c\($0)" }))
        #expect(s.coverFlowCovers(large: false).subtracting(visible.values) == ["c43", "c57"])
        #expect(visible["L48"] == "c48" && visible["L52"] == "c52" && visible["L53"] == nil)  // a large cover shows its album
        #expect(visible.count == 13 + 5)
        s.top.sel = 2
        #expect(s.coverFlowVisibleCovers.count == 9 + 5)  // small 0 to 8, large 0 to 4
    }

    /// CLA-308 (letter strip taken out, Jason 01:29 JST 12-18): the phone loads the same covers,
    /// in the same order, as the Mac; no cover per letter is added at the end.
    @Test func thePhoneLoadsNoLetterCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneLoadsNoLetterCovers") }

        var s = withCoverFlow((0..<100).map { "\(["A", "B", "C", "D"][$0 / 25])\($0 < 10 ? "0" : "")\($0)" })
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            var t = t
            t.coverID = "c\(i)"
            t.largeCoverID = "L\(i)"
            return t
        }
        send(&s, .select, now: 150)
        s.top.sel = 60
        let mac = s.coverFlowLoadOrder(near: 30, ahead: 1), macShort = s.coverFlowLoadOrder(near: 0, ahead: 1)
        s.platform = .phone
        #expect(s.coverFlowLoadOrder(near: 30, ahead: 1) == mac)
        #expect(s.coverFlowLoadOrder(near: 0, ahead: 1) == macShort)
        #expect(!macShort.contains("c0") && !macShort.contains("c25"))
    }
}
