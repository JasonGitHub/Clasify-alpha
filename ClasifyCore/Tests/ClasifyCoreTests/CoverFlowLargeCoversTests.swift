import Testing
@testable import ClasifyCore

/// CLA-202: the large covers that Cover Flow draws near the middle (`coverFlowLargeCovers`),
/// which the phone's cover loader keeps in memory.
@Suite struct CoverFlowLargeCoversTests {
    /// Ten albums; each song has a default cover "c<i>" and a large cover "L<i>" (none on album 3).
    func withLargeCovers() -> AppState {
        var s = withCoverFlow(tenAlbums)
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            var t = t
            t.coverID = "c\(i)"
            t.largeCoverID = i == 3 ? nil : "L\(i)"
            return t
        }
        return s
    }

    @Test func theMiddleAlbumAndTwoOnEachSideAreKept() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMiddleAlbumAndTwoOnEachSideAreKept") }

        var s = withLargeCovers()
        #expect(s.coverFlowLargeCovers.isEmpty)  // the main menu: no Cover Flow
        send(&s, .select, now: 150)
        #expect(s.top.screen == .coverFlow)
        let near = s.coverFlowAlbums[(s.top.sel - 2)...(s.top.sel + 2)].map(\.id)
        let expected = Set(near.compactMap { s.albumLargeCovers[$0] })
        #expect(s.coverFlowLargeCovers == expected && expected.count >= 4)
    }

    @Test func theEndsKeepOnlyTheAlbumsThatExist() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theEndsKeepOnlyTheAlbumsThatExist") }

        var s = withLargeCovers()
        send(&s, .select, now: 150)
        s.top.sel = 0
        let first = s.coverFlowAlbums.prefix(3).map(\.id)
        #expect(s.coverFlowLargeCovers == Set(first.compactMap { s.albumLargeCovers[$0] }))
        s.top.sel = s.coverFlowAlbums.count + 5  // out of range: the last album
        let last = s.coverFlowAlbums.suffix(3).map(\.id)
        #expect(s.coverFlowLargeCovers == Set(last.compactMap { s.albumLargeCovers[$0] }))
    }

    @Test func anAlbumWithNoLargeCoverAddsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumWithNoLargeCoverAddsNothing") }

        var s = withLargeCovers()
        send(&s, .select, now: 150)
        #expect(!s.coverFlowLargeCovers.contains { !$0.hasPrefix("L") })
        #expect(AppState.coverFlowLargeNear == 2)
    }
}
