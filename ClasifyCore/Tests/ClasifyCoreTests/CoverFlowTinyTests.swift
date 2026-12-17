import Testing
@testable import ClasifyCore

/// CLA-308 part 1: which small copies Cover Flow's covers get, and in what order.
@Suite struct CoverFlowTinyTests {
    /// Five albums A-E: A small + large, B small, C none, D small, E the same small cover as A.
    func state(sel: Int) -> AppState {
        var s = withCoverFlow(["A", "B", "C", "D", "E"])
        let covers: [(String?, String?)] = [("a", "A"), ("b", nil), (nil, nil), ("d", nil), ("a", nil)]
        for (i, c) in covers.enumerated() {
            s.library[0].tracks[i].coverID = c.0
            s.library[0].tracks[i].largeCoverID = c.1
        }
        s.stack.append(Frame(screen: .coverFlow))
        s.stack[s.stack.count - 1].sel = sel
        return s
    }

    @Test func theCopyIsKeptUnderTheSmallCoverElseTheLargeOne() {
        #expect(CoverFlowTiny.key(small: "a", large: "A") == "a")
        #expect(CoverFlowTiny.key(small: nil, large: "B") == "B")
        #expect(CoverFlowTiny.key(small: nil, large: nil) == nil)
        #expect(CoverFlowTiny.side == 128)
    }

    /// One copy per key; an album with no cover gets none (today's notes square); the files to
    /// read are the small one, then the large one.
    @Test func everyItemWithACoverGetsOneCopy() {
        let items = CoverFlowTiny.items(in: state(sel: 0))
        #expect(items == [
            .init(key: "a", sources: ["a", "A"]),
            .init(key: "b", sources: ["b"]),
            .init(key: "d", sources: ["d"]),
        ])
    }

    /// The copies nearest the selected item come first, then outward, the earlier one at a tie.
    @Test func theNearestCopiesComeFirst() {
        #expect(CoverFlowTiny.items(in: state(sel: 3)).map(\.key) == ["d", "b", "a"])
        #expect(CoverFlowTiny.items(in: state(sel: 1)).map(\.key) == ["b", "a", "d"])
    }

    /// The phone draws the small copies; the Mac does not.
    @Test func onlyThePhoneHasTheSmallCopies() {
        #expect(Features(.phone).coverFlowTiny)
        #expect(!Features(.mac).coverFlowTiny)
        #expect(!Features(.macStore).coverFlowTiny)
    }
}
