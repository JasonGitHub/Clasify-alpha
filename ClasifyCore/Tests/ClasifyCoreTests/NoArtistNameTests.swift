import Testing
@testable import ClasifyCore

/// CLA-447: a library artist with no name (from a file the person added) gives no row in
/// Artists. Its song stays in the library's songs.
@Suite struct NoArtistNameTests {
    static let blue = Album(id: "applemusic:album:l.blue", name: "Blue", artist: "Joni Mitchell")
    static let songs = [
        Track(id: "applemusic:song:b1", title: "All I Want", artist: "Joni Mitchell", duration: 100, album: blue, number: 1),
        Track(id: "applemusic:song:f1", title: "Upbeat", artist: "", duration: 100, album: blue, number: 2),
    ]

    func state(all: Bool) -> AppState {
        var s = AppState(platform: .mac)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: Self.songs))
        s.loadedTracks.insert(Playlist.libraryID); s.readAt[Playlist.libraryID] = 100
        if all {
            s.library.append(Playlist(id: Playlist.allSongsID, name: "", tracks: Self.songs))
            s.loadedTracks.insert(Playlist.allSongsID); s.readAt[Playlist.allSongsID] = 100
        }
        s.artists = [
            Playlist(id: "applemusic:artist:none", name: "", tracks: []),
            Playlist(id: "applemusic:artist:spaces", name: " ", tracks: []),
            Playlist(id: "applemusic:artist:joni", name: "Joni Mitchell", tracks: []),
        ]
        s.artistsLoaded = true
        return s
    }

    @Test(arguments: [false, true]) func anArtistWithNoNameGivesNoRow(all: Bool) {
        let s = state(all: all)
        #expect(s.artistRows.map(\.name) == ["Joni Mitchell"])
        #expect(s.allTracks(in: Playlist.libraryID).map(\.id).contains("applemusic:song:f1"))
    }
}
