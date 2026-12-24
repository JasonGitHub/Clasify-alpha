import Testing
@testable import ClasifyCore

/// CLA-250 (CTO on #756): how long the album lists take with a big library and All list.
/// Prints the time of one call; the CI log shows the numbers (debug build, Linux runner).
@Suite struct AlbumsSpeedTests {
    @Test func albumListTimings() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) albumListTimings") }

        func album(_ id: String, _ name: String, _ artist: String) -> Album {
            Album(id: "applemusic:album:" + id, name: name, artist: artist)
        }
        // 1000 library songs on 250 albums; 1000 playlist-only songs on 250 more albums.
        var library: [Track] = [], outside: [Track] = []
        for a in 0..<250 {
            let lib = album("l.\(a)", "Library Album \(a)", "Artist \(a % 80)")
            let own = album("Outside Album \(a)\u{1F}Other \(a % 60)", "Outside Album \(a)", "Other \(a % 60)")
            for n in 1...4 {
                library.append(Track(id: "applemusic:song:l\(a).\(n)", title: "Song \(n)", artist: "Artist \(a % 80)",
                                     duration: 200, album: lib, number: n))
                outside.append(Track(id: "applemusic:song:o\(a).\(n)", title: "Song \(n)", artist: "Other \(a % 60)",
                                     duration: 200, album: own, number: n))
            }
        }
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .albums)]
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: library))
        s.library.append(Playlist(id: Playlist.allSongsID, name: "", tracks: library + outside))
        s.loadedTracks.formUnion([Playlist.libraryID, Playlist.allSongsID])
        for p in 0..<50 {
            s.library.append(Playlist(id: "applemusic:playlist:p.\(p)", name: "Playlist \(p)", tracks: []))
        }
        s.artists = (0..<80).map { Playlist(id: "applemusic:artist:\($0)", name: "Artist \($0)", tracks: []) }
        s.artistsLoaded = true
        #expect(s.albums.count == 500)

        let runs = 20
        func ms(_ name: String, _ body: () -> Int) {
            var size = 0
            let time = ContinuousClock().measure { for _ in 0..<runs { size = body() } }
            let each = Double(time.components.attoseconds) / 1e15 / Double(runs) + Double(time.components.seconds) * 1000 / Double(runs)
            print("CLA-250 timing: \(name) = \(each) ms per call (\(size) items)")
        }
        let middle = "applemusic:album:Outside Album 125\u{1F}Other 5"
        ms("albums") { s.albums.count }
        ms("coverFlowAlbums") { s.coverFlowAlbums.count }
        ms("rows(for: albums)") { s.rows(for: s.top).count }
        ms("album(_:) outside") { s.album(middle) == nil ? 0 : 1 }
        ms("album(_:) library") { s.album("applemusic:album:l.200") == nil ? 0 : 1 }
        ms("tracks(in:) outside album") { s.tracks(in: middle).count }
        ms("outsideTracks") { s.outsideTracks.count }
        ms("artistRows (step E)") { s.artistRows.count }
        ms("tracks(in:) outside artist, not opened") { s.tracks(in: Playlist.outsideArtistID("Other 5")).count }
    }
}
