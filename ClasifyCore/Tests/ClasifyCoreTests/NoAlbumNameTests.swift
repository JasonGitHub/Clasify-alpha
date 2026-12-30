import Testing
@testable import ClasifyCore

/// CLA-447: a library song with no album name (a file the person added) gave an empty first row
/// in Albums. It gets no row in Albums or Cover Flow, and stays in the library's songs.
@Suite struct NoAlbumNameTests {
    static let blue = Album(id: "applemusic:album:l.blue", name: "Blue", artist: "Joni Mitchell")
    static let noName = Album(id: "applemusic:album:l.none", name: "", artist: "Someone")
    static let spaces = Album(id: "applemusic:album:l.spaces", name: "  ", artist: "Someone")
    static let songs = [
        Track(id: "applemusic:song:b1", title: "All I Want", artist: "Joni Mitchell", duration: 100, album: blue, number: 1),
        Track(id: "applemusic:song:f1", title: "Upbeat", artist: "Someone", duration: 100, album: noName),
        Track(id: "applemusic:song:f2", title: "Other", artist: "Someone", duration: 100, album: spaces),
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
        return s
    }

    @Test(arguments: [false, true]) func aSongWithNoAlbumNameGivesNoAlbumRow(all: Bool) {
        let s = state(all: all)
        #expect(s.albums.map(\.name) == ["Blue"])
        #expect(s.coverFlowAlbums.map(\.name) == ["Blue"])
        // The song stays in the library's songs.
        #expect(s.allTracks(in: Playlist.libraryID).map(\.id).contains("applemusic:song:f1"))
    }
}
