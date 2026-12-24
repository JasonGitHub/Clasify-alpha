import Testing
@testable import ClasifyCore

/// Smooth moves C1 (Jason's OK 19:38 JST 12-19): `albumCovers` and `albumLargeCovers` are kept
/// in the album list box (`AlbumListCache`), as `coverFlowAlbums` is, so a Cover Flow redraw
/// no longer walks all the songs twice.
@Suite struct CoverListsCacheTests {
    /// Ten albums; each song has a default cover "c<i>" and a large cover "L<i>".
    func withCovers() -> AppState {
        var s = withCoverFlow(tenAlbums)
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            var t = t
            t.coverID = "c\(i)"
            t.largeCoverID = "L\(i)"
            return t
        }
        return s
    }

    @Test func aBoxBuildsEachCoverListOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBoxBuildsEachCoverListOnce") }

        let box = AlbumListCache()
        var made = 0
        for _ in 0..<3 { _ = box.covers(large: false) { made += 1; return ["a": "c1"] } }
        #expect(made == 1)
        let large = box.covers(large: true) { made += 1; return ["a": "L1"] }
        #expect(large == ["a": "L1"] && made == 2)
        #expect(box.covers(large: false) { [:] } == ["a": "c1"])
    }

    @Test func theKeptListsAreTheWalk() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theKeptListsAreTheWalk") }

        let s = withCovers()
        #expect(!s.albumCovers.isEmpty)
        #expect(s.albumCovers == s.albumCoverIDs(large: false))
        #expect(s.albumLargeCovers == s.albumCoverIDs(large: true))
    }

    /// A new cover in the library (a reread, a remembered cover ID) is seen at once: a change
    /// of `library` puts in a new box. A copy of the state keeps its own lists.
    @Test func aCoverChangeInTheLibraryIsSeen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverChangeInTheLibraryIsSeen") }

        var s = withCovers()
        let album = s.library[0].tracks[0].album!.id
        #expect(s.albumCovers[album] == "c0" && s.albumLargeCovers[album] == "L0")
        let before = s
        s.library[0].tracks = s.library[0].tracks.map { t in
            var t = t
            if t.album?.id == album { t.coverID = "new"; t.largeCoverID = "newL" }
            return t
        }
        #expect(s.albumCovers[album] == "new" && s.albumLargeCovers[album] == "newL")
        #expect(before.albumCovers[album] == "c0" && before.albumLargeCovers[album] == "L0")
        #expect(s.albumCovers == s.albumCoverIDs(large: false))
    }

    /// The Cover Flow setting changes what it shows: the lists follow it.
    @Test func aSettingChangeIsSeen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSettingChangeIsSeen") }

        var s = withCovers()
        let all = s.albumCovers
        s.coverFlowShows = s.coverFlowShows == .all ? .albumsOnly : .all
        #expect(s.albumCovers == s.albumCoverIDs(large: false))
        s.coverFlowShows = s.coverFlowShows == .all ? .albumsOnly : .all
        #expect(s.albumCovers == all)
    }
}
