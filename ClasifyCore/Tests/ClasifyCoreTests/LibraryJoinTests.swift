import Testing
@testable import ClasifyCore

/// CLA-340 / CLA-322 (Jason 21:17 JST 12-15: keep the whole album): a library album that is also
/// an album of playlist songs shows once, as the outside album, with all its songs.
@Suite struct LibraryJoinTests {
    static let sep = "\u{1F}"
    static func cover(_ place: String) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Music/\(place)/300x300bb.jpg" }
    static func picture(_ title: String, _ place: String) -> String {
        "applemusic:album:" + title + sep + OutsideAlbum.pictureMark + "image/thumb/Music/\(place)"
    }

    // F1 (build 101): one library song; the playlist songs credit other artists.
    static let f1Cover = cover("f1/f1.jpg")
    static let f1Library = Album(id: "applemusic:album:1001", name: "F1 The Album", artist: "Various Artists")
    static let f1 = picture("F1 The Album", "f1/f1.jpg")
    static func f1Song(_ id: String, _ title: String, _ artist: String, _ number: Int) -> Track {
        Track(id: "applemusic:song:" + id, title: title, artist: artist, duration: 100, coverID: f1Cover,
              album: Album(id: f1, name: "F1 The Album", artist: artist), number: number)
    }
    static let f1Owned = Track(id: "applemusic:song:i.lib1", title: "Lose My Mind", artist: "Don Toliver & Doja Cat", duration: 100,
                               coverID: f1Cover, album: f1Library, number: 1)
    static let f1Playlist = [
        f1Song("p1", "Lose My Mind", "Don Toliver & Doja Cat", 1),  // the playlist's copy of the owned song
        f1Song("p2", "Drive", "Ed Sheeran", 2),
        f1Song("p3", "Underdog", "Tate McRae", 3),
        f1Song("p4", "Bad As I Used To Be", "Chris Stapleton", 4),
    ]

    // CLA-322 (Up Your Alley): same title and artist, no picture of its own.
    static let alley = Album(id: "applemusic:album:2002", name: "Up Your Alley", artist: "Joan Jett & the Blackhearts")
    static let alleyOutside = "applemusic:album:Up Your Alley" + sep + "Joan Jett & the Blackhearts"
    static let alleyOwned = Track(id: "applemusic:song:i.j1", title: "I Hate Myself for Loving You", artist: "Joan Jett & the Blackhearts",
                                  duration: 100, album: alley, number: 1)
    static let alleyPlaylist = [2, 3].map { (n: Int) -> Track in
        Track(id: "applemusic:song:j\(n)", title: "Song \(n)", artist: "Joan Jett & the Blackhearts", duration: 100,
              album: Album(id: alleyOutside, name: "Up Your Alley", artist: "Joan Jett & the Blackhearts"), number: n)
    }

    // A library album that no playlist song has.
    static let blue = Track(id: "applemusic:song:i.b1", title: "Blue", artist: "Joni Mitchell", duration: 100, coverID: cover("bl/blue.jpg"),
                            album: Album(id: "applemusic:album:3003", name: "Blue", artist: "Joni Mitchell"), number: 1)

    static let library = [f1Owned, alleyOwned, blue]
    static let playlist = f1Playlist + alleyPlaylist

    /// Signed in on the iPhone with Apple Music, the library and the All list read.
    func state(library: [Track] = Self.library, playlist: [Track] = Self.playlist) -> AppState {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.coverFlowShows = .albumsOnly
        s.stack = [Frame(screen: .main)]
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: library))
        s.loadedTracks.insert(Playlist.libraryID); s.readAt[Playlist.libraryID] = 100
        s.library.append(Playlist(id: Playlist.allSongsID, name: "", tracks: library + playlist))
        s.loadedTracks.insert(Playlist.allSongsID); s.readAt[Playlist.allSongsID] = 100
        return s
    }

    func ids(_ s: AppState, _ name: String) -> [String] { s.albums.filter { $0.name == name }.map(\.id) }

    @Test func f1ShowsOnceAsTheOutsideAlbumWithAllItsSongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) f1ShowsOnceAsTheOutsideAlbumWithAllItsSongs") }

        let s = state()
        #expect(ids(s, "F1 The Album") == [Self.f1])
        #expect(s.tracks(in: Self.f1).map(\.title) == ["Lose My Mind", "Drive", "Underdog", "Bad As I Used To Be"])
    }

    @Test func anAlbumWithTheSameTitleAndArtistDoesNotShrink() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumWithTheSameTitleAndArtistDoesNotShrink") }
  // CLA-322
        let s = state()
        #expect(ids(s, "Up Your Alley") == [Self.alleyOutside])
        #expect(s.tracks(in: Self.alleyOutside).map(\.id) == ["applemusic:song:i.j1", "applemusic:song:j2", "applemusic:song:j3"])
    }

    @Test func twoAlbumsWithOneTitleAndTwoPicturesStayTwo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) twoAlbumsWithOneTitleAndTwoPicturesStayTwo") }

        let live = Track(id: "applemusic:song:i.l1", title: "Intro", artist: "Band A", duration: 100, coverID: Self.cover("a/live.jpg"),
                         album: Album(id: "applemusic:album:4004", name: "Live", artist: "Band A"), number: 1)
        let other = Track(id: "applemusic:song:o1", title: "Intro", artist: "Band B", duration: 100, coverID: Self.cover("b/live.jpg"),
                          album: Album(id: Self.picture("Live", "b/live.jpg"), name: "Live", artist: "Band B"), number: 1)
        let s = state(library: [live], playlist: [other])
        #expect(ids(s, "Live").sorted() == ["applemusic:album:4004", Self.picture("Live", "b/live.jpg")].sorted())
    }

    @Test func aLibraryAlbumWithNoPlaylistSongStaysAsToday() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLibraryAlbumWithNoPlaylistSongStaysAsToday") }

        let s = state()
        #expect(ids(s, "Blue") == ["applemusic:album:3003"])
        #expect(s.tracks(in: "applemusic:album:3003").map(\.id) == ["applemusic:song:i.b1"])
    }

    /// CTO (1): after a hold-Center add the library has the song and the playlist keeps its copy:
    /// the song shows once, as the playlist's copy (the one on screen before, and the ID that a
    /// resume spot saved); the entry keeps its ID and its Cover Flow place.
    @Test func afterAHoldCenterAddTheSongShowsOnceAndCoverFlowStays() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterAHoldCenterAddTheSongShowsOnceAndCoverFlowStays") }

        var s = state(library: [Self.alleyOwned, Self.blue])
        s.stack.append(Frame(screen: .coverFlow))
        s.top.sel = s.coverFlowAlbums.firstIndex { $0.id == Self.f1 } ?? -1
        s.coverFlowAlbum = Self.f1
        let before = s.top.sel
        #expect(before >= 0 && s.tracks(in: Self.f1).count == 4)
        s.library[0].tracks = Self.library  // the library reread after the add
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: Self.library + Self.playlist))
        #expect(s.top.sel == before && s.coverFlowAlbums[s.top.sel].id == Self.f1 && s.coverFlowAlbum == Self.f1)
        let songs = s.tracks(in: Self.f1)
        #expect(songs.filter { $0.title == "Lose My Mind" }.map(\.id) == ["applemusic:song:p1"])
        #expect(songs.count == 4)
    }

    /// CTO on #917: the joined entry shows the library album's name and album artist (F1: "Various
    /// Artists", once, with all its songs). A hold-Center add that joins it changes that line but
    /// not its ID or its place in Albums and Cover Flow (the order sorts by the title only).
    @Test func theJoinedEntryShowsTheLibraryAlbumsNameAndArtistAndDoesNotMoveAtAnAdd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theJoinedEntryShowsTheLibraryAlbumsNameAndArtistAndDoesNotMoveAtAnAdd") }

        // The playlist's title in other case, so the name changes at the add too.
        let lower = Self.f1Playlist.map { song -> Track in
            var song = song
            song.album?.name = "f1 the album"
            return song
        }
        var s = state(library: [Self.alleyOwned, Self.blue], playlist: lower + Self.alleyPlaylist)
        s.stack.append(Frame(screen: .coverFlow))
        let index = s.albums.firstIndex { $0.id == Self.f1 }
        let flow = s.coverFlowAlbums.firstIndex { $0.id == Self.f1 }
        #expect(index != nil && flow != nil && s.album(Self.f1)?.name == "f1 the album")
        s.library[0].tracks = Self.library  // the library reread after the add
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: Self.library + lower + Self.alleyPlaylist))
        #expect(s.albums.firstIndex { $0.id == Self.f1 } == index)
        #expect(s.coverFlowAlbums.firstIndex { $0.id == Self.f1 } == flow)
        let shown = s.albums.filter { Album.SortKey($0.name).name == Album.SortKey("F1 The Album").name }
        #expect(shown.map { "\($0.name) / \($0.artist ?? "")" } == ["F1 The Album / Various Artists"])
        #expect(s.tracks(in: Self.f1).count == 4)
    }

    /// Codex on #917: when the catalog album read fails, the outside album's known songs keep
    /// the owned song that joins them by artist line (it had no usable picture), each song once.
    @Test func theKnownSongsKeepTheOwnedSongThatJoinsByArtistLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theKnownSongsKeepTheOwnedSongThatJoinsByArtistLine") }

        let line = "applemusic:album:F1 The Album" + Self.sep
        let owned = Track(id: "applemusic:song:i.lib2", title: "Just Keep Watching", artist: "Tate McRae", duration: 100,
                          album: Album(id: line + "Tate McRae", name: "F1 The Album", artist: "Tate McRae"), number: 5)
        let copy = Track(id: "applemusic:song:i.lib3", title: "Drive", artist: "Ed Sheeran", duration: 100,
                         album: Album(id: line + "Ed Sheeran", name: "F1 The Album", artist: "Ed Sheeran"), number: 2)
        let stranger = Track(id: "applemusic:song:z1", title: "Other", artist: "Someone Else", duration: 100,
                             album: Album(id: line + "Someone Else", name: "F1 The Album", artist: "Someone Else"), number: 9)
        let all = Self.f1Playlist + [owned, copy, stranger]
        let places = OutsideAlbum.songs(of: Self.f1, in: all)
        #expect(places == [0, 1, 2, 3])
        // Tate McRae's line is on the album: joins; Drive is the same song as a playlist copy;
        // a line that no song of the album carries stays out.
        #expect(OutsideAlbum.joinedByLine(places, in: all) == [4])
        #expect(OutsideAlbum.joinedByLine(OutsideAlbum.songs(of: Self.alleyOutside, in: Self.alleyPlaylist), in: Self.alleyPlaylist).isEmpty)
    }

    /// Codex on #917: when the playlist copy of an owned song has no cover and the owned song has
    /// one, the kept copy takes the owned song's cover, so the joined entry keeps its cover.
    @Test func theKeptPlaylistCopyTakesTheOwnedSongsCoverWhenItHasNone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theKeptPlaylistCopyTakesTheOwnedSongsCoverWhenItHasNone") }

        var owned = Self.alleyOwned
        owned.coverID = "applemusic-library:alley-small"
        owned.largeCoverID = "applemusic-library:alley-large"
        let copy = Track(id: "applemusic:song:j1", title: owned.title, artist: owned.artist, duration: 100,
                         album: Album(id: Self.alleyOutside, name: "Up Your Alley", artist: owned.artist), number: 1)
        let s = state(library: [owned], playlist: [copy] + Self.alleyPlaylist)
        let songs = s.tracks(in: Self.alleyOutside)
        #expect(songs.map(\.id) == ["applemusic:song:j1", "applemusic:song:j2", "applemusic:song:j3"])
        #expect(songs.first?.coverID == "applemusic-library:alley-small" && songs.first?.largeCoverID == "applemusic-library:alley-large")
    }

    /// A saved library album ID (resume spot, Cover Flow's last album) finds the joined entry.
    @Test func aSavedLibraryAlbumIDFindsTheJoinedEntry() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSavedLibraryAlbumIDFindsTheJoinedEntry") }

        let s = state()
        let albums = s.coverFlowAlbums
        #expect(s.coverFlowIndex(of: Self.f1Library.id, in: albums) == albums.firstIndex { $0.id == Self.f1 })
        #expect(s.coverFlowAlbumID(of: Self.f1Owned) == Self.f1)  // Now Playing's cover tap
        #expect(s.tracks(in: Self.f1Library.id).map(\.id) == ["applemusic:song:i.lib1"])  // its owned songs still play
    }

    /// CTO (2): with the Library setting "Library only" no playlist album shows: as today.
    @Test func withLibraryOnlyTheLibraryAlbumStaysAsToday() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withLibraryOnlyTheLibraryAlbumStaysAsToday") }

        var s = state()
        s.songsScope = .libraryOnly
        #expect(ids(s, "F1 The Album") == [Self.f1Library.id])
        #expect(ids(s, "Up Your Alley") == [Self.alley.id])
        #expect(s.tracks(in: Self.alley.id).map(\.id) == ["applemusic:song:i.j1"])
    }

    /// CTO (4): the playlist songs left the playlists: a saved outside ID finds the library album
    /// with the same title and picture (owned songs only, today's rule).
    @Test func aSavedOutsideIDFindsTheLibraryAlbumWhenThePlaylistSongsLeft() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSavedOutsideIDFindsTheLibraryAlbumWhenThePlaylistSongsLeft") }

        let s = state(playlist: Self.alleyPlaylist)
        let albums = s.coverFlowAlbums
        #expect(ids(s, "F1 The Album") == [Self.f1Library.id])
        #expect(s.coverFlowIndex(of: Self.f1, in: albums) == albums.firstIndex { $0.id == Self.f1Library.id })
    }

    /// CTO on #917 (2): the title part must match whole (as `joins` compares it), not as the tail
    /// of a longer title; case and accents aside.
    @Test func aSavedOutsideIDMatchesTheWholeTitleOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSavedOutsideIDMatchesTheWholeTitleOnly") }

        let blue = Track(id: "applemusic:song:i.k1", title: "So What", artist: "Miles Davis", duration: 100, coverID: Self.cover("kb/kb.jpg"),
                         album: Album(id: "applemusic:album:5005", name: "blue", artist: "Miles Davis"), number: 1)
        #expect(LibraryJoin.libraryAlbum(forOutside: Self.picture("Kind of Blue", "kb/kb.jpg"), in: [blue]) == nil)
        #expect(LibraryJoin.libraryAlbum(forOutside: Self.picture("Blue", "kb/kb.jpg"), in: [blue]) == "applemusic:album:5005")
        #expect(LibraryJoin.libraryAlbum(forOutside: Self.picture("Blue", "kb/other.jpg"), in: [blue]) == nil)
    }

    /// CTO on #917 (1): Now Playing's cover tap on an owned song of a joined album opens the
    /// joined entry (all songs), at its Cover Flow place, with the outside entry's artist line.
    @Test func theNowPlayingCoverTapOnAnOwnedSongOpensTheJoinedEntry() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNowPlayingCoverTapOnAnOwnedSongOpensTheJoinedEntry") }

        var s = state()
        s.words.coverOpensAlbum = true
        s.current = TrackRef(playlist: Playlist.libraryID, track: Self.f1Owned.id)
        s.isPlaying = true
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        let place = s.coverFlowAlbums.firstIndex { $0.id == Self.f1 }
        #expect(s.coverTapAlbum?.id == Self.f1 && s.coverTapAlbum?.index == place)
        send(&s, .nowCoverTap, now: 151)
        #expect(s.stack.map(\.screen) == [.main, .coverFlow, .albumPanel(album: Self.f1), .now])
        #expect(s.stack[1].sel == place && s.coverFlowAlbum == Self.f1)
        // CTO on #917: the library album's name and album artist.
        #expect(s.album(Self.f1)?.name == "F1 The Album" && s.album(Self.f1)?.artist == "Various Artists")
        #expect(s.tracks(in: Self.f1).count == 4)
    }

    /// Codex on #917: a playing playlist song that keeps its album's old artist-line ID (CLA-333:
    /// the album moved to its picture ID) still opens the entry that Cover Flow shows.
    @Test func theNowPlayingCoverTapOnAnOldArtistLineIDOpensTheMovedEntry() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNowPlayingCoverTapOnAnOldArtistLineIDOpensTheMovedEntry") }

        var s = state()
        s.words.coverOpensAlbum = true
        let old = "applemusic:album:F1 The Album" + Self.sep + "Ed Sheeran"
        let song = Track(id: "applemusic:song:x1", title: "Drive", artist: "Ed Sheeran", duration: 100,
                         album: Album(id: old, name: "F1 The Album", artist: "Ed Sheeran"), number: 2)
        s.library.append(Playlist(id: "applemusic:playlist:p.mix", name: "Mix", tracks: [song]))
        s.loadedTracks.insert("applemusic:playlist:p.mix")
        s.current = TrackRef(playlist: "applemusic:playlist:p.mix", track: song.id)
        s.isPlaying = true
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        let place = s.coverFlowAlbums.firstIndex { $0.id == Self.f1 }
        #expect(place != nil && s.coverTapAlbum?.id == Self.f1 && s.coverTapAlbum?.index == place)
    }

    /// CTO (3): the proof line on his phone, counts only.
    @Test func theCountLineSaysHowLibraryAlbumsJoin() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCountLineSaysHowLibraryAlbumsJoin") }

        #expect(LibraryJoin.countLine(Self.library + Self.playlist)
            == "library albums: 1 joined by picture, 1 by artist line, 1 not joined")
    }
}
