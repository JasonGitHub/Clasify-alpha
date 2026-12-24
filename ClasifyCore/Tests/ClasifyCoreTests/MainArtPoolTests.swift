import Testing
@testable import ClasifyCore

/// CLA-303 (Jason "ok" 14:26 JST 12-14): the main menu's default covers come from the albums and
/// playlists that Cover Flow shows, not only from the library's albums.
@Suite struct MainArtPoolTests {
    static let chill = "applemusic:playlist:chill", abba = "applemusic:playlist:abba", same = "applemusic:playlist:same"

    /// The main menu on Apple Music: the albums Blue (c0) and Aja (c1) in the library, an
    /// outside album (o1) from a playlist song, and the playlists Chill (own cover pc), Abba
    /// Mix (no cover) and Same (its own cover is Blue's, c0). All lists read.
    func appleMusic() -> AppState {
        var s = mainMenu()
        s.service = .appleMusic; s.words = .appleMusic
        let songs = ["Blue", "Aja"].enumerated().map { i, name in
            Track(id: "t\(i)", title: "t\(i)", artist: "a", duration: 100, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: name))
        }
        let outside = Track(id: "o", title: "o", artist: "z", duration: 100, coverID: "o1",
                            album: Album(id: "applemusic:album:o", name: "Elsewhere"))
        s.library = [
            Playlist(id: Playlist.libraryID, name: "", tracks: songs),
            Playlist(id: Playlist.allSongsID, name: "", tracks: songs + [outside]),
            Playlist(id: Self.chill, name: "Chill", tracks: [], trackCount: 1, coverID: "pc", largeCoverID: "pl"),
            Playlist(id: Self.abba, name: "Abba Mix", tracks: [], trackCount: 3),
            Playlist(id: Self.same, name: "Same", tracks: [], trackCount: 1, coverID: "c0"),
        ]
        s.loadedTracks = [Playlist.libraryID, Playlist.allSongsID]
        s.playlistsLoaded = true
        s.artRow = nil  // a default row
        return s
    }

    func covers(_ s: AppState) -> Set<String> { Set(s.artPool.compactMap(\.coverID)) }

    @Test func theDefaultCoversAreCoverFlowsAlbumsAndPlaylists() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theDefaultCoversAreCoverFlowsAlbumsAndPlaylists") }

        var s = appleMusic()
        #expect(s.coverFlowShows == .all && s.songsScope == .all)
        #expect(covers(s) == ["c0", "c1", "o1", "pc"])
        s.refreshArt()
        #expect(Set(s.mainArt.compactMap(\.coverID)) == ["c0", "c1", "o1", "pc"])
        // The playlist comes as a cover-only track with its Cover Flow covers, small and large.
        let chill = s.artPool.first { $0.id == Self.chill }
        #expect(chill?.coverID == "pc" && chill?.largeCoverID == "pl")
    }

    /// The CTO's ask: an album that is in the library and also comes as a playlist's cover is in
    /// the pool once.
    @Test func aCoverThatTwoShareIsInOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverThatTwoShareIsInOnce") }

        let s = appleMusic()
        #expect(s.artPool.filter { $0.coverID == "c0" }.count == 1)
        #expect(s.artPool.count == 4)
        #expect(!s.artPool.contains { $0.id == Self.same } && !s.artPool.contains { $0.id == Self.abba })
    }

    @Test func albumsOnlyLeavesThePlaylistsOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) albumsOnlyLeavesThePlaylistsOut") }

        var s = appleMusic()
        s.coverFlowShows = .albumsOnly
        #expect(covers(s) == ["c0", "c1", "o1"])
    }

    @Test func libraryOnlyLeavesTheOutsideAlbumsOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) libraryOnlyLeavesTheOutsideAlbumsOut") }

        var s = appleMusic()
        s.songsScope = .libraryOnly
        #expect(covers(s) == ["c0", "c1", "pc"])
    }

    /// A playlist with no own picture takes its first song's cover, as in Cover Flow (CLA-254).
    @Test func aPlaylistWithNoPictureTakesItsFirstSongsCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlaylistWithNoPictureTakesItsFirstSongsCover") }

        var s = appleMusic()
        let song = Track(id: "p", title: "p", artist: "b", duration: 100, coverID: "song-cover", largeCoverID: "song-large")
        s.library[3] = Playlist(id: Self.abba, name: "Abba Mix", tracks: [song], trackCount: 1)
        let abba = s.artPool.first { $0.id == Self.abba }
        #expect(abba?.coverID == "song-cover" && abba?.largeCoverID == "song-large")
        #expect(abba?.coverID == s.albumCovers[Self.abba])
    }

    /// Spotify has no outside albums and no playlist covers in Cover Flow: the covers of its
    /// Liked Songs, as before.
    @Test func spotifyKeepsItsLikedSongsCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) spotifyKeepsItsLikedSongsCovers") }

        var s = mainMenu()
        s.artRow = nil
        let liked = (0..<4).map { i in
            Track(id: "l\(i)", title: "l\(i)", artist: "a", duration: 100, coverID: "lc\(i / 2)",
                  album: Album(id: "spotify:album:\(i / 2)", name: "Album \(i / 2)"))
        }
        s.library = [Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: liked)]
        #expect(s.service == .spotify && s.albumsList == Playlist.likedSongsID)
        #expect(s.artPool.map(\.id) == ["l0", "l2"])
        s.refreshArt()
        #expect(Set(s.mainArt.compactMap(\.coverID)) == ["lc0", "lc1"])
    }

    /// An album whose songs have different covers shows its first song's, as in Cover Flow.
    @Test func anAlbumGivesTheCoverThatCoverFlowShows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumGivesTheCoverThatCoverFlowShows") }

        var s = appleMusic()
        let album = Album(id: "applemusic:album:0", name: "Blue")
        s.library[0].tracks.append(Track(id: "t9", title: "t9", artist: "a", duration: 100, coverID: "c9", album: album))
        #expect(s.albumCovers[album.id] == "c0" && !covers(s).contains("c9"))
    }

    /// The pool is kept until an input changes, so `refreshArt` does not build it each time.
    @Test func thePoolIsKeptUntilTheLibraryChanges() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePoolIsKeptUntilTheLibraryChanges") }

        var s = appleMusic()
        #expect(covers(s).contains("pc"))
        s.library[2].coverID = "pc2"
        #expect(covers(s).contains("pc2") && !covers(s).contains("pc"))
    }
}
