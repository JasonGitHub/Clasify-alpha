import Testing
@testable import ClasifyCore

/// CLA-220 (Jason 17:42 JST 12-12): on Apple Music, Cover Flow can show the playlists too, mixed
/// A to Z with the albums. "They should just work like albums, except for the parts that can't."
@Suite struct CoverFlowPlaylistsTests {
    static let chill = "applemusic:playlist:chill", abba = "applemusic:playlist:abba"

    /// The main menu on Apple Music with the albums Blue and Aja (the library's songs read) and
    /// the playlists Chill and Abba Mix (the list read), all read at 100.
    func appleMusic(playlistTracks: Bool = false) -> AppState {
        var s = mainMenu()
        s.service = .appleMusic; s.words = .appleMusic
        let songs = ["Blue", "Aja"].enumerated().map { i, name in
            Track(id: "t\(i)", title: "t\(i)", artist: "a", duration: 100, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: name))
        }
        let chill = [Track(id: "p1", title: "p1", artist: "b", duration: 100, coverID: "song-cover")]
        s.library = [
            Playlist(id: Playlist.libraryID, name: "", tracks: songs),
            Playlist(id: Self.chill, name: "Chill", tracks: playlistTracks ? chill : [], trackCount: 1, coverID: "pc", largeCoverID: "pl"),
            Playlist(id: Self.abba, name: "Abba Mix", tracks: [], trackCount: 3),
        ]
        // CLA-250: the All list is read and has no song that only a playlist has, so Cover
        // Flow shows the library's albums and opens with no quiet read of it.
        s.loadedTracks = [Playlist.libraryID, Playlist.allSongsID]
        if playlistTracks { s.loadedTracks.insert(Self.chill) }
        s.playlistsLoaded = true
        s.readAt[Playlist.libraryID] = 100; s.readAt[Playlist.allSongsID] = 100
        s.readAt[AppState.readKey(.playlists)] = 100
        return s
    }

    func names(_ s: AppState) -> [String] { s.coverFlowAlbums.map(\.name) }

    /// CLA-202: the large covers that Cover Flow keeps in memory near the middle count the
    /// playlists in it too.
    @Test func coverFlowKeepsThePlaylistsLargeCoversNearTheMiddle() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowKeepsThePlaylistsLargeCoversNearTheMiddle") }

        var s = appleMusic()
        s.stack.append(Frame(screen: .coverFlow))
        s.top.sel = names(s).firstIndex(of: "Chill")!
        #expect(s.coverFlowLargeCovers.contains("pl"))
    }

    /// CLA-235: with a playlist in the middle, the cover loader keeps its own small cover (the
    /// selection counts in `coverFlowAlbums`, not in `albums`, which has no playlists).
    @Test func coverFlowKeepsThePlaylistsSmallCoversNearTheMiddle() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowKeepsThePlaylistsSmallCoversNearTheMiddle") }

        var s = appleMusic()
        s.stack.append(Frame(screen: .coverFlow))
        s.top.sel = names(s).firstIndex(of: "Chill")!
        #expect(s.coverFlowCovers(large: false).contains("pc"))
        #expect(s.coverFlowCovers(large: true).isSuperset(of: ["pc", "pl"]))
        s.stack.removeLast()
        #expect(s.coverFlowCovers(large: true).isEmpty)  // no Cover Flow
    }

    @Test func allMixesThePlaylistsAToZWithTheAlbums() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) allMixesThePlaylistsAToZWithTheAlbums") }

        let s = appleMusic()
        #expect(s.coverFlowShows == .all && names(s) == ["Abba Mix", "Aja", "Blue", "Chill"])
        #expect(s.coverFlowAlbums.map(\.artist) == [nil, "a", "a", nil])  // no artist: the label says "Playlist"
        #expect(s.albums.map(\.name) == ["Aja", "Blue"])  // the Albums screen keeps its albums
        // A playlist shows its own cover; with none and its songs not read, none (CLA-254).
        #expect(s.albumCovers[Self.chill] == "pc" && s.albumLargeCovers[Self.chill] == "pl")
        #expect(s.albumCovers[Self.abba] == nil)
        #expect(s.rows(for: Frame(screen: .coverFlow)).count == 4)
        #expect(s.coverFlowItem(Self.chill) == Album(id: Self.chill, name: "Chill"))
    }

    @Test func albumsOnlyShowsTheAlbums() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) albumsOnlyShowsTheAlbums") }

        var s = appleMusic()
        s.coverFlowShows = .albumsOnly
        #expect(names(s) == ["Aja", "Blue"] && s.albumCovers[Self.chill] == nil && s.coverFlowItem(Self.chill) == nil)
    }

    @Test func theSettingsRowSwitchesAndIsSaved() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSettingsRowSwitchesAndIsSaved") }

        var s = appleMusic()
        send(&s, .wheel(99), .select)  // Settings, the last row
        #expect(s.top.screen == .settings)
        let rows = s.rows(for: s.top)
        #expect(rows.firstIndex(of: .coverFlowShows) == rows.firstIndex(of: .songsScope).map { $0 + 1 })  // after Songs (CLA-223)
        s.top.sel = rows.firstIndex(of: .coverFlowShows)!
        send(&s, .select)
        #expect(s.coverFlowShows == .albumsOnly && s.settings.coverFlowShows == .albumsOnly)
        send(&s, .select)
        #expect(s.coverFlowShows == .all)
        let store = FakeSettings()
        var saved = Settings()
        saved.coverFlowShows = .albumsOnly
        saved.save(to: store)
        #expect(store.values["settings.coverFlow"] == "Albums only" && Settings(from: store).coverFlowShows == .albumsOnly)
        #expect(Settings(from: FakeSettings()).coverFlowShows == .all)  // All by default
    }

    @Test func spotifyAndOnThisMacShowAlbumsOnlyWithNoRow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) spotifyAndOnThisMacShowAlbumsOnlyWithNoRow") }

        for words in [LibraryWords.spotify, .local] {
            var s = appleMusic()
            s.words = words
            #expect(!s.rows(for: Frame(screen: .settings)).contains(.coverFlowShows))
            #expect(s.coverFlowAlbums == s.albums && s.albumCovers[Self.chill] == nil)
        }
        var spotify = withCoverFlow(["Blue", "Aja"])
        spotify.library.append(Playlist(id: "spotify:playlist:x", name: "Abba", tracks: [], coverID: "pc"))
        spotify.playlistsLoaded = true
        #expect(spotify.coverFlowAlbums == spotify.albums)
        #expect(send(&spotify, .select, now: 150) == [])  // Cover Flow opens with no playlist read
    }

    @Test func aPlaylistCoverOpensItsPanelAndPlaysAsAnAlbumDoes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlaylistCoverOpensItsPanelAndPlaysAsAnAlbumDoes") }

        var s = appleMusic()
        #expect(send(&s, .select, now: 150) == [])  // Cover Flow; both lists read 50 s ago: no read
        #expect(s.top.screen == .coverFlow && names(s)[s.top.sel] == "Blue")  // the middle of four
        send(&s, .wheel(1), now: 151)
        #expect(names(s)[s.top.sel] == "Chill" && s.coverFlowAlbum == Self.chill)
        // Select: the song panel, which reads the playlist's songs as an album's.
        let fx = send(&s, .select, now: 152)
        #expect(s.top.screen == .albumPanel(album: Self.chill) && fx == [.fetchTracks(token: s.tok, playlist: Self.chill)])

        var read = appleMusic(playlistTracks: true)
        send(&read, .select, .wheel(1), now: 150)
        send(&read, .play, now: 151)
        #expect(read.current == TrackRef(playlist: Self.chill, track: "p1") && read.top.screen == .now)
        #expect(read.nowOverCovers)  // the middle cover flies to Now Playing
        send(&read, .menu, now: 152)
        // Cover Flow opens again on the playing playlist.
        send(&read, .menu, .select, now: 153)
        #expect(read.top.screen == .coverFlow && names(read)[read.top.sel] == "Chill")
    }

    @Test func coverFlowReadsAnOldPlaylistListAndStaysOnItsCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowReadsAnOldPlaylistListAndStaysOnItsCover") }

        var s = appleMusic()
        s.readAt[AppState.readKey(.playlists)] = 0
        #expect(send(&s, .select, now: 150) == [.refreshPlaylists])
        #expect(names(s)[s.top.sel] == "Blue")
        // A new playlist sorts before Blue: Cover Flow stays on Blue. The read covers come in.
        send(&s, .playlistsRefreshed([
            Playlist(id: "applemusic:playlist:new", name: "Aardvark", tracks: []),
            Playlist(id: Self.chill, name: "Chill", tracks: [], coverID: "pc2"),
        ]), now: 151)
        #expect(names(s) == ["Aardvark", "Aja", "Blue", "Chill"] && names(s)[s.top.sel] == "Blue")
        #expect(s.albumCovers[Self.chill] == "pc2")
    }

    /// CLA-254 (Jason 16:32 JST 12-13, build 41: "Purchased Music" showed the notes): a
    /// playlist with no own picture takes the cover of its first song that has one.
    func abbaSongs(_ s: inout AppState, _ tracks: [Track]) {
        let i = s.library.firstIndex { $0.id == Self.abba }!
        s.library[i].tracks = tracks; s.library[i].trackCount = tracks.count
        s.loadedTracks.insert(Self.abba)
    }

    func song(_ id: String, cover: String?, large: String? = nil) -> Track {
        Track(id: id, title: id, artist: "b", duration: 100, coverID: cover, largeCoverID: large)
    }

    @Test func aPlaylistWithNoPictureTakesItsFirstSongsCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlaylistWithNoPictureTakesItsFirstSongsCover") }

        var s = appleMusic()
        abbaSongs(&s, [song("s0", cover: nil), song("s1", cover: "s1-small", large: "s1-large"), song("s2", cover: "s2-small")])
        #expect(s.albumCovers[Self.abba] == "s1-small" && s.albumLargeCovers[Self.abba] == "s1-large")
        s.stack.append(Frame(screen: .coverFlow))
        s.top.sel = names(s).firstIndex(of: "Abba Mix")!
        #expect(s.coverFlowCovers(large: true).isSuperset(of: ["s1-small", "s1-large"]))
        #expect(s.library.first { $0.id == Self.abba }?.coverID == nil)  // the playlist's own cover stays unset
    }

    @Test func aPlaylistWithItsOwnPictureKeepsItWhenItsSongsHaveCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlaylistWithItsOwnPictureKeepsItWhenItsSongsHaveCovers") }

        let s = appleMusic(playlistTracks: true)  // Chill's song has "song-cover"
        #expect(s.albumCovers[Self.chill] == "pc" && s.albumLargeCovers[Self.chill] == "pl")
    }

    @Test func aPlaylistWithNoSongsOrNoSongCoverStaysOnTheNotes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlaylistWithNoSongsOrNoSongCoverStaysOnTheNotes") }

        var s = appleMusic()
        abbaSongs(&s, [])
        #expect(s.albumCovers[Self.abba] == nil && s.albumLargeCovers[Self.abba] == nil)
        abbaSongs(&s, [song("s0", cover: nil), song("s1", cover: nil)])
        #expect(s.albumCovers[Self.abba] == nil && s.albumLargeCovers[Self.abba] == nil)
        #expect(Playlist.songCover([]) == nil)
    }

    /// Build 130 (Jason 19:23 JST 12-18): offline, the playlist reread skips the catalog read, so
    /// the songs come with no cover, and "Purchased Music" lost the cover of its first song.
    /// A reread that finds no song cover keeps the known one; an empty playlist has none.
    @Test func aRereadWithNoSongCoverKeepsTheKnownCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRereadWithNoSongCoverKeepsTheKnownCover") }

        let known: (small: String, large: String?) = ("s1-small", "s1-large")
        let kept = Playlist.songCover([song("s1", cover: nil), song("s2", cover: nil)], known: known)
        #expect(kept?.small == "s1-small" && kept?.large == "s1-large")
        #expect(Playlist.songCover([song("s9", cover: "s9-small")], known: known)?.small == "s9-small")
        #expect(Playlist.songCover([], known: known) == nil)
        #expect(Playlist.songCover([song("s1", cover: nil)], known: nil) == nil)
    }

    /// Build 131 (Jason 20:56 JST 12-18): after a start with no network, "Purchased Music" and
    /// "Today's Country" had no cover. The library's song read could not say the songs' covers
    /// (`coverUnknown`) and did not look at the cover IDs remembered from the last launches.
    /// The first song with a cover, found or remembered, gives the playlist's cover.
    @Test func anOfflineStartTakesTheFirstSongsRememberedCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOfflineStartTakesTheFirstSongsRememberedCover") }

        func unknown(_ id: String) -> Track {
            var t = song(id, cover: nil)
            t.coverUnknown = true
            return t
        }
        let remembered: [String: (small: String, large: String?)] = ["s2": ("s2-small", "s2-large"), "s3": ("s3-small", nil)]
        let look: (String) -> (small: String, large: String?)? = { remembered[$0] }
        let first = Playlist.songCover([unknown("s1"), unknown("s2"), unknown("s3")], known: nil, remembered: look)
        #expect(first?.small == "s2-small" && first?.large == "s2-large")
        // A cover the read found, before it, wins.
        #expect(Playlist.songCover([song("s0", cover: "s0-small"), unknown("s2")], known: nil, remembered: look)?.small == "s0-small")
        // A song the read answered with no cover takes no remembered one.
        #expect(Playlist.songCover([song("s2", cover: nil)], known: nil, remembered: look) == nil)
        // Nothing found or remembered: the known cover stays (#1039); an empty playlist has none.
        #expect(Playlist.songCover([unknown("s9")], known: ("k", nil), remembered: look)?.small == "k")
        #expect(Playlist.songCover([], known: ("k", nil), remembered: look) == nil)
    }

    @Test func theSongCoverFollowsAReread() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSongCoverFollowsAReread") }

        var s = appleMusic()
        abbaSongs(&s, [song("s1", cover: "s1-small")])
        #expect(s.albumCovers[Self.abba] == "s1-small")
        s.refreshing.insert(Self.abba)
        send(&s, .tracksRefreshed(playlist: Self.abba, tracks: [song("s9", cover: "s9-small"), song("s1", cover: "s1-small")]))
        #expect(s.albumCovers[Self.abba] == "s9-small")
        // A song with only a small cover: the large look-up has none, as for an album.
        #expect(s.albumLargeCovers[Self.abba] == nil)
    }

    /// Codex on #761: the library's song cover (`coverFromSong`) gives way to the songs read
    /// later, so a reread of the songs moves it; an own picture never does.
    @Test func theLibrarysSongCoverFollowsTheSongsReadLater() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLibrarysSongCoverFollowsTheSongsReadLater") }

        var s = appleMusic()
        let i = s.library.firstIndex { $0.id == Self.abba }!
        s.library[i].coverID = "old-small"; s.library[i].largeCoverID = "old-large"; s.library[i].coverFromSong = true
        #expect(s.albumCovers[Self.abba] == "old-small" && s.albumLargeCovers[Self.abba] == "old-large")  // songs not read
        s.refreshing.insert(Self.abba)
        abbaSongs(&s, [song("s1", cover: "s1-small")])
        send(&s, .tracksRefreshed(playlist: Self.abba, tracks: [song("s9", cover: "new-small", large: "new-large")]))
        #expect(s.albumCovers[Self.abba] == "new-small" && s.albumLargeCovers[Self.abba] == "new-large")
        // A song list with no cover keeps the library's song cover.
        s.refreshing.insert(Self.abba)
        send(&s, .tracksRefreshed(playlist: Self.abba, tracks: [song("s0", cover: nil)]))
        #expect(s.albumCovers[Self.abba] == "old-small")
    }

    @Test func aPlaylistKeepsItsCoverWhenItsSongsAreRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlaylistKeepsItsCoverWhenItsSongsAreRead") }

        var s = appleMusic()
        send(&s, .select, .wheel(1), now: 150)
        send(&s, .select, now: 151)  // the panel reads Chill's songs
        send(&s, .tracksLoaded(token: s.tok, playlist: Self.chill,
                               tracks: [Track(id: "p1", title: "p1", artist: "b", duration: 100, coverID: "song-cover")]), now: 152)
        #expect(s.tracks(in: Self.chill).map(\.id) == ["p1"])
        #expect(s.albumCovers[Self.chill] == "pc" && s.albumLargeCovers[Self.chill] == "pl")
        #expect(s.library.first { $0.id == Self.chill }?.coverID == "pc")
    }

    /// CLA-247 (Jason, build 35): Cover Flow opened before the playlist list was read (the phone
    /// reads it after Albums and Songs at launch) shows only the albums. When the list comes, the
    /// middle cover stays the same album, but its place in the list moves, so the strip, which
    /// glides on every change of the selected place, slid by itself over the new covers.
    @Test func playlistsThatComeAfterCoverFlowOpensMoveTheSelectedPlace() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playlistsThatComeAfterCoverFlowOpensMoveTheSelectedPlace") }

        var s = appleMusic()
        s.library.removeAll { !Playlist.isHidden($0.id) }  // the playlist list is not read yet
        s.playlistsLoaded = false
        s.readAt[AppState.readKey(.playlists)] = nil
        #expect(send(&s, .select, now: 150) == [.refreshPlaylists])  // Cover Flow; the list reads
        #expect(s.top.loading)  // CLA-247 (build 36): the open waits for the list, at most 1.5 s
        send(&s, .tick, now: 151.5)  // the list is late: Cover Flow opens with the albums
        #expect(s.top.screen == .coverFlow && names(s) == ["Aja", "Blue"])
        #expect(s.top.sel == 1 && names(s)[s.top.sel] == "Blue")
        send(&s, .playlistsRefreshed([
            Playlist(id: Self.chill, name: "Chill", tracks: []),
            Playlist(id: Self.abba, name: "Abba Mix", tracks: []),
        ]), now: 152)
        // The same album in the middle, at another place: the strip must not glide for this.
        #expect(names(s) == ["Abba Mix", "Aja", "Blue", "Chill"])
        #expect(names(s)[s.top.sel] == "Blue" && s.top.sel == 2)
    }
}
