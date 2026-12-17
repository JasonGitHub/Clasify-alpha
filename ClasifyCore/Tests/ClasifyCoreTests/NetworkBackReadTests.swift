import Testing
@testable import ClasifyCore

/// CLA-367 (Codex on #982): the network came back (`.libraryStale`) while a list's first read
/// still ran. Its answer may have skipped the catalog covers, so it shows, but it is not fresh:
/// the list reads again at once, as a background reread that ran then does (CLA-274).
@Suite struct NetworkBackReadTests {
    static let song = Track(id: "s1", title: "s1", artist: "x", duration: 100,
                            album: Album(id: "applemusic:album:a", name: "A", artist: "x"), number: 1)

    @Test func aFirstReadThatRanWhenTheNetworkCameBackReadsAgain() {
        var s = mainMenu()
        send(&s, .libraryWords(.appleMusic))
        send(&s, .wheel(3), .select)  // Albums: its first read runs
        #expect(s.top.loading)
        send(&s, .libraryStale)
        let fx = send(&s, .tracksLoaded(token: s.top.token, playlist: Playlist.libraryID, tracks: [Self.song]))
        #expect(!s.top.loading && s.tracks(in: Playlist.libraryID).map(\.id) == ["s1"])  // the answer shows
        #expect(fx.contains(.refreshTracks(playlist: Playlist.libraryID)))  // and reads again
    }

    @Test func aFirstReadWithNoNetworkReturnStaysFresh() {
        var s = mainMenu()
        send(&s, .libraryWords(.appleMusic))
        send(&s, .wheel(3), .select)
        let fx = send(&s, .tracksLoaded(token: s.top.token, playlist: Playlist.libraryID, tracks: [Self.song]))
        #expect(!fx.contains(.refreshTracks(playlist: Playlist.libraryID)))
    }
}
