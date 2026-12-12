import Testing
@testable import ClasifyCore

/// CLA-235: the play log names the action that asked for a playlist read, by its case name only.
@Suite struct PlaylistsRereadLogTests {
    @Test func theLogNamesTheCauseWithoutItsValues() {
        #expect(Store.caseName(.play) == "play")
        #expect(Store.caseName(.libraryStale) == "libraryStale")
        let song = Track(id: "secret-id", title: "t", artist: "a", duration: 1)
        #expect(Store.caseName(.tracksLoaded(token: 1, playlist: "p", tracks: [song])) == "tracksLoaded")
    }
}
