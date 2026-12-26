import Testing
@testable import ClasifyCore

/// CLA-406: an artist's albums on the iPhone (`Screen.artistAlbums`, `AppState.artistAlbums`):
/// the list, its rows and its switch.
@Suite struct ArtistAlbumsTests {
    typealias A = AlbumsFromAllTests
    static let joni = "applemusic:artist:0", queen = "applemusic:artist:1", duran = "applemusic:artist:2"

    /// The iPhone with the library, its artists and the All list read, and the switch on.
    /// `more` library songs come after `AlbumsFromAllTests.library`; `lists` after the All list's.
    func state(more: [Track] = [], lists: [Track] = [], artists: [Playlist] = OutsideArtistsTests.libraryArtists) -> AppState {
        var s = A().state(platform: .phone)
        s.library = [
            Playlist(id: Playlist.libraryID, name: "", tracks: A.library + more),
            Playlist(id: Playlist.allSongsID, name: "", tracks: A.library + more + A.all.dropFirst(A.library.count) + lists),
        ]
        s.artists = Playlist.byName(artists, \.name); s.artistsLoaded = true
        s.artistAlbumsTest = true
        return s
    }
    func names(_ s: AppState, _ id: String) -> [String]? { s.artistAlbums(id)?.map(\.name) }
    func rows(_ s: AppState, _ id: String) -> [Row] { s.rows(for: Frame(screen: .artistAlbums(artist: id))) }

    static let hejira = A.song("h1", "Joni Mitchell", A.album("l.hej", "Hejira", "Joni Mitchell"), 1)
    static let all = A.song("all1", "Joni Mitchell", A.album("l.all", "All", "Joni Mitchell"), 1)

    // MARK: the list

    @Test func aLibraryArtistHasItsAlbumsInTheOrderOfAlbums() {
        let s = state(more: [Self.hejira, Self.all])
        #expect(names(s, Self.joni) == ["All", "Blue", "Hejira"])
        let ids = Set(s.artistAlbums(Self.joni)?.map(\.id) ?? [])
        #expect(s.artistAlbums(Self.joni) == s.albums.filter { ids.contains($0.id) })
        #expect(names(s, Self.queen) == ["Greatest Hits"])  // Queen's, not ABBA's
    }

    @Test func aPlaylistOnlyArtistHasTheAlbumsOfItsPlaylistSongs() {
        let s = state(lists: [A.song("g1", "Steely Dan", A.own("Gaucho", "Steely Dan"), 1)])
        #expect(names(s, OutsideArtistsTests.steelyDan) == ["Aja", "Gaucho"])
        #expect(names(s, OutsideArtistsTests.abba) == ["Greatest Hits"])
        #expect(s.artistAlbums(OutsideArtistsTests.abba)?.first?.id == A.own("Greatest Hits", "ABBA").id)
    }

    /// The songs that "All" shows have the artist as the song's artist or the album's artist
    /// (`AppleMusicReads.order(of:in:)`). A filter by the album's artist alone is another rule: it
    /// misses the compilation, and the row would come in when the songs are read.
    @Test func anAlbumByOthersWithASongOfTheArtistCounts() {
        let s = state(more: [A.song("rio", "Duran Duran", A.album("l.rio", "Rio", "Duran Duran"), 1)])
        #expect(names(s, Self.duran) == ["Now 80s", "Rio"])
        #expect(s.albums.filter { $0.artist == "Duran Duran" }.map(\.name) == ["Rio"])  // the other rule
        // The other way: an album by the artist whose song has another artist line.
        let feat = state(more: [A.song("f1", "Queen & David Bowie", A.album("l.hot", "Hot Space", "Queen"), 1)])
        #expect(names(feat, Self.queen) == ["Greatest Hits", "Hot Space"])
    }

    @Test func aLibraryAlbumThatShowsAsAPlaylistAlbumCountsOnce() {  // CLA-340
        var s = LibraryJoinTests().state()
        s.platform = .phone
        let own = LibraryJoinTests.library.first { $0.album?.name == "F1 The Album" }
        s.artists = [Playlist(id: Self.joni, name: own?.artist ?? "", tracks: [])]; s.artistsLoaded = true
        #expect(own != nil && s.libraryJoins[own?.album?.id ?? ""]?.outside == LibraryJoinTests.f1)
        #expect(s.artistAlbums(Self.joni)?.filter { $0.name == "F1 The Album" }.map(\.id) == [LibraryJoinTests.f1])
    }

    @Test func aSongWithNoAlbumAddsNoRow() {
        var single = A.song("solo", "Joni Mitchell", A.blue); single.album = nil
        #expect(names(state(more: [single]), Self.joni) == ["Blue"])
    }

    // MARK: the rows

    @Test func theFirstRowIsAllSongsAlsoWithAnAlbumNamedAll() {
        let s = state(more: [Self.all])
        // Blue shows as the playlist's album that it joins (CLA-340), as on Albums.
        let blue = s.albums.first { $0.name == "Blue" }?.id ?? ""
        #expect(rows(s, Self.joni) == [.artistSongs(Self.joni), .album("applemusic:album:l.all"), .album(blue)])
        #expect(s.libraryJoins[A.blue.id]?.outside == blue)
    }

    @Test func theScreenIsAHalfListThatReadsAsAlbums() {
        var s = state()
        let screen = Screen.artistAlbums(artist: Self.joni)
        #expect(screen.isList && s.isHalf(screen) && s.isLoaded(screen))
        #expect(s.readKey(screen) == s.readKey(.albums))
        s.stack.append(Frame(screen: screen))
        #expect(s.halfRow == .artistSongs(Self.joni) && s.shownRows == visibleRows)
        s.loadedTracks.remove(Playlist.libraryID)
        #expect(!s.isLoaded(screen))
    }

    // MARK: the settings

    @Test func theLibrarySettingFiltersAsOnAlbums() {
        var s = state()
        s.songsScope = .libraryOnly
        #expect(names(s, Self.joni) == ["Blue"])
        #expect(s.artistAlbums(OutsideArtistsTests.steelyDan) == nil)
    }

    @Test func offlineModeKeepsTheAlbumsWithADownloadedSongOfTheArtist() {
        // Now 80s has a downloaded song, but not one by Duran Duran: "All" does not show it.
        let other = A.song("n9", "Queen", A.now80s, 2)
        var s = state(more: [Self.hejira, other])
        #expect(names(s, Self.joni) == ["Blue", "Hejira"] && names(s, Self.duran) == ["Now 80s"])
        s.offlineSetting = true
        send(&s, .downloadedRead(DownloadedSet(songs: [Self.hejira.id, other.id])))
        #expect(names(s, Self.joni) == ["Hejira"])
        #expect(names(s, Self.duran) == [])
        #expect(rows(s, Self.duran) == [.artistSongs(Self.duran)])
        s.offlineSetting = false
        #expect(names(s, Self.joni) == ["Blue", "Hejira"])
    }

    // MARK: known, or not

    /// The launch gap: the app shows Artists, but the library list is not in. The albums are not
    /// known then, also for a playlist-only artist (its albums can still join a library album).
    @Test func beforeTheLibraryListTheAlbumsAreNotKnown() {
        var s = state()
        let library = s.library.removeFirst()
        s.loadedTracks.remove(Playlist.libraryID)
        #expect(s.artistRows.contains { $0.id == Self.joni })
        #expect(s.artistAlbums(Self.joni) == nil && s.artistAlbums(OutsideArtistsTests.steelyDan) == nil)
        #expect(rows(s, Self.joni) == [.artistSongs(Self.joni)])
        s.library.append(library); s.loadedTracks.insert(Playlist.libraryID)
        #expect(names(s, Self.joni) == ["Blue"] && names(s, OutsideArtistsTests.steelyDan) == ["Aja"])
    }

    @Test func anUnknownArtistHasNoList() {
        var s = state()
        #expect(s.artistAlbums("applemusic:artist:99") == nil)
        s.artistsLoaded = false
        #expect(s.artistAlbums(Self.joni) == nil)
    }

    @Test func aNewLibraryListGivesANewAlbumList() {
        var s = state()
        #expect(names(s, Self.joni) == ["Blue"])
        let before = s
        s.library[0].tracks.append(Self.hejira)
        #expect(names(s, Self.joni) == ["Blue", "Hejira"] && names(before, Self.joni) == ["Blue"])
    }

    // MARK: the switch and analytics

    @Test func theSwitchIsOffForEveryone() {
        for platform in [Platform.mac, .macStore, .phone] { #expect(!Features(platform).artistAlbums) }
        var mac = AppState(platform: .mac)
        mac.artistAlbumsTest = true
        #expect(!mac.features.artistAlbums && state().features.artistAlbums)
    }

    @Test func analyticsUseTheValuesOfArtistsAndAlbums() {
        let screen = Screen.artistAlbums(artist: Self.joni)
        #expect(screen.eventName == "artists")
        #expect(state().listKind(screen) == state().listKind(.albums))
    }
}
