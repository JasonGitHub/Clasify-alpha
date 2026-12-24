import Testing
@testable import ClasifyCore

/// CLA-235: the play log names the action that asked for a playlist read, by its case name only.
@Suite struct PlaylistsRereadLogTests {
    @Test func theLogNamesTheCauseWithoutItsValues() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLogNamesTheCauseWithoutItsValues") }

        #expect(Store.caseName(.play) == "play")
        #expect(Store.caseName(.libraryStale) == "libraryStale")
        let song = Track(id: "secret-id", title: "t", artist: "a", duration: 1)
        #expect(Store.caseName(.tracksLoaded(token: 1, playlist: "p", tracks: [song])) == "tracksLoaded")
    }
}
