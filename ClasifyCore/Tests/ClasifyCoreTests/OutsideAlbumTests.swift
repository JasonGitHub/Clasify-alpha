import Testing
@testable import ClasifyCore

/// CLA-333 (Jason, build 94: "Colors of Bach" 3 times in Cover Flow): the playlist songs of one
/// release that are not in the library are one album, whatever each song's artist line says.
@Suite struct OutsideAlbumTests {
    /// The cover addresses as `CoverURL` makes them: Apple's image server, the picture's place,
    /// then the size (`CoverURL.apple(template:size:)` fills the template's last part).
    static let cover300 = "https://is1-ssl.mzstatic.com/image/thumb/Music126/v4/0a/1b/2c/0a1b2c3d/196871000000.jpg/300x300bb.jpg"
    static let cover640 = "https://is4-ssl.mzstatic.com/image/thumb/Music126/v4/0a/1b/2c/0a1b2c3d/196871000000.jpg/640x640bb.jpg"
    static let otherCover = "https://is1-ssl.mzstatic.com/image/thumb/Music116/v4/9f/8e/7d/9f8e7d6c/888880000000.jpg/300x300bb.jpg"
    static let lines = [
        "Eldbjørg Hemsing & Norwegian String Quintet",
        "Eldbjørg Hemsing, Louisa Tuck & Tim Allhoff",
        "Eldbjørg Hemsing, Norwegian String Quintet & Tim Allhoff",
    ]

    @Test func threeArtistLinesOfOneReleaseAreOneAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) threeArtistLinesOfOneReleaseAreOneAlbum") }

        let keys = Set(Self.lines.map { OutsideAlbum.key(title: "Colors of Bach", artist: $0, cover: Self.cover300) })
        #expect(keys.count == 1)
    }

    @Test func theSameTitleWithAnotherPictureIsAnotherAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSameTitleWithAnotherPictureIsAnotherAlbum") }

        let one = OutsideAlbum.key(title: "Greatest Hits", artist: "ABBA", cover: Self.cover300)
        let two = OutsideAlbum.key(title: "Greatest Hits", artist: "ABBA", cover: Self.otherCover)
        #expect(one != two)
    }

    @Test func aSongWithNoPictureKeepsTodaysKey() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongWithNoPictureKeepsTodaysKey") }

        #expect(OutsideAlbum.key(title: "Aja", artist: "Steely Dan", cover: nil) == "Aja\u{1F}Steely Dan")
        // Not Apple's image server, or no size at the end: no picture, today's key.
        #expect(OutsideAlbum.key(title: "Aja", artist: "Steely Dan", cover: "https://example.com/a/300x300bb.jpg") == "Aja\u{1F}Steely Dan")
        #expect(OutsideAlbum.picture("https://is1-ssl.mzstatic.com/image/thumb/Music/x.jpg") == nil)
    }

    @Test func thePictureLeavesOutTheHostAndTheSize() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePictureLeavesOutTheHostAndTheSize") }

        #expect(OutsideAlbum.picture(Self.cover300) == "image/thumb/Music126/v4/0a/1b/2c/0a1b2c3d/196871000000.jpg")
        #expect(OutsideAlbum.picture(Self.cover300) == OutsideAlbum.picture(Self.cover640))
    }

    /// The play log line that shows on Jason's library whether one release keeps one picture.
    @Test func theCountLineCountsAlbumsByPictureAndByArtistLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCountLineCountsAlbumsByPictureAndByArtistLine") }

        let song = { (i: Int, title: String, artist: String, cover: String?) in
            Track(id: "applemusic:song:n\(i)", title: "n\(i)", artist: artist, duration: 100,
                  album: Album(id: "applemusic:album:" + OutsideAlbum.key(title: title, artist: artist, cover: cover), name: title, artist: artist))
        }
        let library = Track(id: "applemusic:song:l1", title: "l1", artist: "Joni Mitchell", duration: 100,
                            album: Album(id: "applemusic:album:l.blue", name: "Blue", artist: "Joni Mitchell"))
        let tracks = Self.lines.enumerated().map { song($0.offset, "Colors of Bach", $0.element, Self.cover300) }
            + [song(3, "Colors of Bach", Self.lines[0], Self.cover640),  // the same picture at another size
               song(4, "Greatest Hits", "ABBA", Self.cover300),
               song(5, "Greatest Hits", "ABBA", Self.otherCover),       // one title, two pictures
               song(6, "Aja", "Steely Dan", nil), song(7, "Aja", "Steely Dan", nil),
               library, Track(id: "applemusic:song:x", title: "x", artist: "Y", duration: 100)]
        #expect(OutsideAlbum.countLine(tracks)
            == "outside albums: 3 by picture, 1 by artist line, 1 titles with more than one picture, 1 pictures with more than one artist line")
        #expect(OutsideAlbum.countLine([])
            == "outside albums: 0 by picture, 0 by artist line, 0 titles with more than one picture, 0 pictures with more than one artist line")
    }

    @Test func theArtistLineIsThePartAllSongsShare() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theArtistLineIsThePartAllSongsShare") }

        #expect(OutsideAlbum.artist(Self.lines) == "Eldbjørg Hemsing")
        #expect(OutsideAlbum.artist(["A & B", "A, C & D", "A, B, E"]) == "A")
        #expect(OutsideAlbum.artist(["A & B", "A & B, C"]) == "A & B")
        // A name that every song carries whole is never cut.
        #expect(OutsideAlbum.artist(["Simon & Garfunkel", "Simon & Garfunkel"]) == "Simon & Garfunkel")
        #expect(OutsideAlbum.artist(["Simon & Garfunkel", "Simon & Garfunkel, Paul Desmond"]) == "Simon & Garfunkel")
        // No shared part: the first song's line. Case and accents aside, as in the rest of the albums.
        #expect(OutsideAlbum.artist(["A", "B & C"]) == "A")
        #expect(OutsideAlbum.artist(["Björk & X", "bjork, Y"]) == "Björk")
        #expect(OutsideAlbum.artist([]) == nil)
    }

    /// The albums list: one row for the release, with the shared artist line; a library album of
    /// the same name and artist still takes its songs (`Album.joinKey`).
    @Test func albumsShowTheReleaseOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) albumsShowTheReleaseOnce") }

        let key = { (artist: String) in Album(id: "applemusic:album:" + OutsideAlbum.key(title: "Colors of Bach", artist: artist, cover: Self.cover300),
                                              name: "Colors of Bach", artist: artist) }
        let songs = Self.lines.enumerated().map { i, line in
            Track(id: "applemusic:song:c\(i)", title: "c\(i)", artist: line, duration: 100, album: key(line), number: i + 1)
        }
        let blue = Album(id: "applemusic:album:l.blue", name: "Blue", artist: "Joni Mitchell")
        let library = [Track(id: "applemusic:song:b1", title: "b1", artist: "Joni Mitchell", duration: 100, album: blue, number: 1)]
        let joining = Track(id: "applemusic:song:b2", title: "b2", artist: "Joni Mitchell", duration: 100,
                            album: Album(id: "applemusic:album:" + OutsideAlbum.key(title: "Blue", artist: "Joni Mitchell", cover: Self.otherCover),
                                         name: "Blue", artist: "Joni Mitchell"), number: 2)
        var s = AppState(platform: .mac)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: library))
        s.loadedTracks.insert(Playlist.libraryID); s.readAt[Playlist.libraryID] = 100
        s.library.append(Playlist(id: Playlist.allSongsID, name: "", tracks: library + songs + [joining]))
        s.loadedTracks.insert(Playlist.allSongsID); s.readAt[Playlist.allSongsID] = 100
        #expect(s.albums.map { "\($0.name) / \($0.artist ?? "")" } == ["Blue / Joni Mitchell", "Colors of Bach / Eldbjørg Hemsing"])
        let bach = s.albums[1].id
        #expect(s.tracks(in: bach).count == 3)
        #expect(s.album(bach)?.artist == "Eldbjørg Hemsing")
        // The partly owned album stays one row, with its library song only.
        #expect(s.tracks(in: blue.id).map(\.id) == ["applemusic:song:b1"])
    }
}
