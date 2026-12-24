import Testing
@testable import ClasifyCore

/// #1353 (P2, build 184): one album shows twice in the album strip (same title and artist).
/// These tests find which paths make two entries for what a person sees as one album. The
/// album entries of songs outside the library are keyed by title and cover picture (CLA-333),
/// so songs of one album that carry two pictures make two entries.
@Suite struct AlbumShownTwiceTests {
    typealias A = AlbumsFromAllTests
    static func cover(_ place: String) -> String { "https://is1-ssl.mzstatic.com/image/thumb/\(place)/300x300bb.jpg" }
    /// A song outside the library of "V (Deluxe)" by Maroon 5 with cover picture `place`, as
    /// `AppleMusicReads.track` keys it.
    static func v(_ id: String, _ place: String, number: Int, artist: String = "Maroon 5") -> Track {
        let album = Album(id: "applemusic:album:" + OutsideAlbum.key(title: "V (Deluxe)", artist: artist, cover: cover(place)),
                          name: "V (Deluxe)", artist: artist)
        return Track(id: "applemusic:song:" + id, title: id, artist: artist, duration: 100, coverID: cover(place),
                     album: album, number: number)
    }

    /// The state of `AlbumsFromAllTests` with these songs added to the All list and, when given,
    /// Favorite Songs.
    func state(all extra: [Track], favorites: [Track]? = nil) -> AppState {
        var s = A().state(platform: .phone)
        if let i = s.library.firstIndex(where: { $0.id == Playlist.allSongsID }) { s.library[i].tracks += extra }
        if let favorites {
            s.library.insert(Playlist(id: Playlist.likedSongsID, name: "Favorite Songs", tracks: favorites), at: 0)
            s.loadedTracks.insert(Playlist.likedSongsID)
        }
        return s
    }

    func entries(_ s: AppState, _ title: String = "V (Deluxe)") -> [String] {
        s.coverFlowAlbums.filter { $0.name == title }.map { "\($0.name) / \($0.artist ?? "")" }
    }

    @Test func favoritesPathASongOnlyInFavoriteSongsWithAnotherPicture() {
        // Two playlist songs with picture P; a Favorite Songs-only song of the same album with picture Q.
        let playlist = [Self.v("v1", "P", number: 1), Self.v("v2", "P", number: 2)]
        #expect(entries(state(all: playlist)) == ["V (Deluxe) / Maroon 5"])  // before #1346's path: once
        let s = state(all: playlist, favorites: [Self.v("v3", "Q", number: 3)])
        withKnownIssue("#1353: one album, two pictures, two entries") {
            #expect(entries(s) == ["V (Deluxe) / Maroon 5"])
        }
        #expect(entries(s) == ["V (Deluxe) / Maroon 5", "V (Deluxe) / Maroon 5"])  // as Jason saw it
    }

    @Test func allListPathTwoPlaylistSongsWithTwoPictures() {
        // No Favorite Songs at all: the same split from two playlists' copies (the log's
        // "6 titles with more than one picture" counts these in the All list).
        let s = state(all: [Self.v("v1", "P", number: 1), Self.v("v3", "Q", number: 3)])
        withKnownIssue("#1353: one album, two pictures, two entries") {
            #expect(entries(s) == ["V (Deluxe) / Maroon 5"])
        }
        #expect(entries(s) == ["V (Deluxe) / Maroon 5", "V (Deluxe) / Maroon 5"])
    }

    /// The library has "V (Deluxe)" with picture P (joined by picture, CLA-340) and the
    /// playlist songs `extra`.
    func withLibraryAlbum(_ extra: [Track]) -> AppState {
        let library = Album(id: "applemusic:album:l.v", name: "V (Deluxe)", artist: "Maroon 5")
        var s = state(all: extra)
        let owned = Track(id: "applemusic:song:l1", title: "l1", artist: "Maroon 5", duration: 100, coverID: Self.cover("P"),
                          album: library, number: 5)
        for id in [Playlist.libraryID, Playlist.allSongsID] {
            if let i = s.library.firstIndex(where: { $0.id == id }) { s.library[i].tracks.insert(owned, at: 0) }
        }
        return s
    }

    @Test func joinPathAnotherPictureWithTheLibrarysArtistLineJoinsByLine() {
        // A song with picture Q and the library album's artist line joins it by line (CLA-250): one entry.
        let s = withLibraryAlbum([Self.v("v1", "P", number: 1), Self.v("v3", "Q", number: 3)])
        print("#1353 join path, same line: \(entries(s))")
        #expect(entries(s) == ["V (Deluxe) / Maroon 5"])
    }

    @Test func joinPathAnotherPictureWithAnotherArtistLineStaysAnEntry() {
        // A song with picture Q and another artist line ("feat."): its own entry, with its line.
        let s = withLibraryAlbum([Self.v("v1", "P", number: 1), Self.v("v3", "Q", number: 3, artist: "Maroon 5 & Kendrick Lamar")])
        print("#1353 join path, other line: \(entries(s))")
        #expect(entries(s) == ["V (Deluxe) / Maroon 5", "V (Deluxe) / Maroon 5 & Kendrick Lamar"])
    }

    @Test func twoReleasesWithOneTitleAndTwoArtistsStayTwo() {
        // Not the fault: the same title by two artists is two albums (as "Greatest Hits" by ABBA and Queen).
        let s = state(all: [Self.v("v1", "P", number: 1), Self.v("x1", "R", number: 1, artist: "Other Band")])
        #expect(Set(entries(s)) == ["V (Deluxe) / Maroon 5", "V (Deluxe) / Other Band"])
    }

    // MARK: The log line (#1353, log only, counts only)

    /// The counts of `s` less those of the state with no "V (Deluxe)" song.
    func added(_ s: AppState) -> [Int] {
        let base = state(all: []).albumsShownTwice, now = s.albumsShownTwice
        return [now.titles - base.titles, now.byPictures - base.byPictures,
                now.withFavorites - base.withFavorites, now.libraryAndOutside - base.libraryAndOutside]
    }

    @Test func theLineCountsEachPath() {
        let playlist = [Self.v("v1", "P", number: 1), Self.v("v2", "P", number: 2)]
        #expect(added(state(all: playlist)) == [0, 0, 0, 0])
        #expect(added(state(all: [Self.v("v1", "P", number: 1), Self.v("v3", "Q", number: 3)])) == [1, 1, 0, 0])
        #expect(added(state(all: playlist, favorites: [Self.v("v3", "Q", number: 3)])) == [1, 0, 1, 0])
        // A song in Favorite Songs and in the All list is no Favorite Songs-only song.
        let both = Self.v("v3", "Q", number: 3)
        #expect(added(state(all: playlist + [both], favorites: [both])) == [1, 1, 0, 0])
        // Two artists: two albums, not counted.
        #expect(added(state(all: [Self.v("v1", "P", number: 1), Self.v("x1", "R", number: 1, artist: "Other Band")])) == [0, 0, 0, 0])
        // Library and outside: the song's own line ("feat.") passes the join by line, and the
        // album's line shows the library album's artist.
        var feat = Self.v("v3", "Q", number: 3)
        feat.artist = "Maroon 5 & Kendrick Lamar"
        let s = withLibraryAlbum([Self.v("v1", "P", number: 1), feat])
        print("#1353 join path, album line: \(entries(s))")
        #expect(added(s) == [1, 0, 0, 1])
    }

    @Test func theLineHasCountsOnly() {
        let s = state(all: [Self.v("v1", "P", number: 1), Self.v("v3", "Q", number: 3)])
        let line = AlbumsShownTwice(titles: 1, byPictures: 1, withFavorites: 0, libraryAndOutside: 0).line
        #expect(line == "albums shown twice: 1 titles with the same artist; 1 by two pictures in the All list, "
            + "0 with a Favorite Songs-only song, 0 library and outside")
        #expect(!s.albumsShownTwice.line.contains("Deluxe") && !s.albumsShownTwice.line.contains("Maroon"))
    }

    @Test func theLogWritesALineWhenTheCountsChange() {
        var log = AlbumsShownTwiceLog()
        var unread = state(all: [Self.v("v1", "P", number: 1), Self.v("v3", "Q", number: 3)])
        unread.loadedTracks.remove(Playlist.allSongsID)
        #expect(unread.albumsHaveAll)
        #expect(log.line(for: unread) == nil)  // the All list is not read yet
        let s = state(all: [Self.v("v1", "P", number: 1), Self.v("v3", "Q", number: 3)])
        let first = log.line(for: s)
        #expect(first == s.albumsShownTwice.line)
        #expect(log.line(for: s) == nil)  // the same lists: no second line
        let one = state(all: [Self.v("v1", "P", number: 1), Self.v("v2", "P", number: 2)])
        if one.albumListsGeneration != s.albumListsGeneration {
            #expect(log.line(for: one) == one.albumsShownTwice.line)  // the counts changed
        }
    }
}
