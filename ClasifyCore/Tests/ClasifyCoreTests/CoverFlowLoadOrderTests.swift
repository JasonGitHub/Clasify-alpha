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

    @Test func theMiddlesLargeCoverComesFirstThenTheDrawnSmallOnesThenTheOtherLargeOnesThenTheRing() {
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
        var s = hundred()
        s.top.sel = 50
        let order = s.coverFlowLoadOrder(near: 30, ahead: -1)
        #expect([order[0]] + order[16..<20] == ["L50", "L49", "L51", "L48", "L52"])
        #expect(order[1] == "c50")
    }

    @Test func withNoRingOnlyTheDrawnCoversLoad() {
        var s = hundred()
        s.top.sel = 50
        let order = s.coverFlowLoadOrder(near: 0, ahead: 1)  // after a memory warning
        #expect(order.count == 20)
        #expect(Set(order) == s.coverFlowCovers(large: true))
    }

    @Test func theEndsGiveOnlyTheAlbumsThatExist() {
        var s = hundred()
        s.top.sel = 0
        let order = s.coverFlowLoadOrder(near: 30, ahead: -1)
        #expect(order[0] == "L0" && Array(order[9..<11]) == ["L1", "L2"])  // 8 drawn small covers at the start
        #expect(order.count == 8 + 3 + 23)
    }

    @Test func nothingWhenCoverFlowIsClosed() {
        var s = hundred()
        send(&s, .menu, now: 151)
        #expect(s.coverFlowLoadOrder(near: 30, ahead: 1).isEmpty)
    }

    @Test func theVisibleCoversLeaveOutTheClearOnesSevenPlacesOut() {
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

    /// CLA-308 part 2: on the phone the letter strip's covers (the first album of each letter)
    /// stay in memory and load LAST, after every cover near the middle, the nearest letter
    /// first, and the start album that holds a letter's place. On the Mac there are none.
    @Test func theLetterCoversLoadAfterEveryNearCover() {
        // 4 letters: A000-A024, B025-B049, C050-C074, D075-D099 (names by their first letter).
        var s = withCoverFlow((0..<100).map { "\(["A", "B", "C", "D"][$0 / 25])\($0 < 10 ? "0" : "")\($0)" })
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            var t = t
            t.coverID = "c\(i)"
            t.largeCoverID = "L\(i)"
            return t
        }
        send(&s, .select, now: 150)
        s.top.sel = 60
        #expect(s.coverFlowLetterCovers.isEmpty)  // the Mac
        let mac = s.coverFlowLoadOrder(near: 30, ahead: 1)
        s.platform = .phone
        #expect(s.coverFlowLetterCovers == ["c50", "c25", "c75", "c0"])  // C here, then B, D, then A
        let order = s.coverFlowLoadOrder(near: 30, ahead: 1)
        // The near covers keep their order; the letter covers not in it come after them.
        #expect(Array(order.prefix(mac.count)) == mac)
        #expect(Array(order.dropFirst(mac.count)) == ["c25", "c0"])  // c50, c75 are in the ring already
        let short = s.coverFlowLoadOrder(near: 0, ahead: 1)  // after a memory warning: no ring
        #expect(Array(short.suffix(3)) == ["c25", "c75", "c0"])
        // A start album holds a place: it may be far from the middle, so it is kept too.
        s.coverFlowLetterStart = s.coverFlowAlbums[30].id
        #expect(s.coverFlowLetterCovers == ["c30", "c50", "c25", "c75", "c0"])
        s.stack.append(Frame(screen: .settings))
        #expect(s.coverFlowLetterCovers.isEmpty)  // Cover Flow does not show
    }
}
