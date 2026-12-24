import Testing
@testable import ClasifyCore

/// #1340 (Jason 23:02 and 23:05 JST 12-24): with Songs set to All, Albums and Cover Flow also show
/// the albums of the songs that only Favorite Songs has (Favorite Songs stays out of the All list,
/// CLA-200), so Now Playing's cover takes the tap for such a song. Nothing else changes: Songs,
/// Shuffle Songs, Artists, About's song count and the queues read the All list as before.
@Suite struct FavoritesAlbumsTests {
    typealias A = AlbumsFromAllTests
    /// Jason's case: a song only in Favorite Songs, not in the library, in no other playlist,
    /// with its own album (title and picture key, as `AppleMusicReads.track` gives it).
    static let etudes = A.own("Etudes", "Soloist")
    static let onlyFavorite = A.song("i.fav", "Soloist", etudes, 3)
    /// Favorite Songs: a library song (b1), a song that a playlist has too (aja1), and Jason's song.
    static let favorites = [A.library[0], A.all[3], onlyFavorite]

    /// `AlbumsFromAllTests.state()` with Favorite Songs read (`favorites`), on the iPhone.
    func state(favorites: [Track] = Self.favorites, allRead: Bool = true) -> AppState {
        var s = A().state(allRead: allRead, platform: .phone)
        s.library.insert(Playlist(id: Playlist.likedSongsID, name: "Favorite Songs", tracks: favorites), at: 0)
        s.loadedTracks.insert(Playlist.likedSongsID); s.readAt[Playlist.likedSongsID] = 100
        return s
    }

    /// Now Playing plays Jason's song from Favorite Songs, opened from the main menu.
    func playingFromFavorites() -> AppState {
        var s = state()
        s.words.coverOpensAlbum = true
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: Self.onlyFavorite.id)
        s.isPlaying = true
        s.stack = [Frame(screen: .main), Frame(screen: .tracks(playlist: Playlist.likedSongsID)), Frame(screen: .now)]
        return s
    }

    func shown(_ s: AppState) -> [String] { A().shown(s) }

    @Test func aSongOnlyInFavoriteSongsGivesItsAlbumAnEntry() {
        let s = state()
        #expect(shown(s) == ["Aja / Steely Dan", "Blue / Joni Mitchell", "Etudes / Soloist", "Greatest Hits / ABBA",
                             "Greatest Hits / Queen", "Now 80s / Various Artists"])
        #expect(s.coverFlowAlbums.contains { $0.id == Self.etudes.id })
        #expect(s.tracks(in: Self.etudes.id) == [Self.onlyFavorite])  // its one known song
        #expect(s.aboutCounts.albums == 6)  // Jason's OK: About's album count counts it
    }

    @Test func theCoverTakesTheTapAndOpensCoverFlowOnItsAlbum() {
        var s = playingFromFavorites()
        #expect(s.coverTapMiss == nil)
        let tap = s.coverTapAlbum
        #expect(tap?.id == Self.etudes.id)
        let fx = send(&s, .nowCoverTap, now: 151)
        let token = s.stack[2].token
        #expect(s.stack.map(\.screen) == [.main, .coverFlow, .albumPanel(album: Self.etudes.id), .now])
        #expect(s.stack[1].sel == tap?.index && s.coverFlowAlbum == Self.etudes.id)
        #expect(fx.contains(.fetchTracks(token: token, playlist: Self.etudes.id)))  // the panel reads as from Cover Flow
        // The catalog read fails: the app answers with the one known song, and the panel shows it, selected.
        send(&s, .tracksLoaded(token: token, playlist: Self.etudes.id, tracks: [Self.onlyFavorite]), now: 152)
        #expect(s.rows(for: s.stack[2]) == [.track(Self.onlyFavorite.id)] && s.stack[2].sel == 0 && !s.stack[2].loading)
    }

    @Test func theSongPlaysFromItsAlbumsPanel() {
        var s = state()
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow), Frame(screen: .albumPanel(album: Self.etudes.id))]
        s.library.append(Playlist(id: Self.etudes.id, name: "", tracks: [Self.onlyFavorite]))
        s.loadedTracks.insert(Self.etudes.id)
        let fx = send(&s, .select, now: 160)
        // The album's list is the play context: the app queues it from `outsideAlbum` (the catalog album, or the known song).
        #expect(fx.contains { if case .load(Self.onlyFavorite.id, Self.etudes.id, _, _) = $0 { true } else { false } }, "\(fx)")
    }

    @Test func aSongAlsoInTheLibraryOrAPlaylistGetsNoSecondEntry() {
        // Favorite Songs with only b1 (library) and aja1 (in a playlist, so in All): the albums as without it.
        let without = A().state(platform: .phone)
        let s = state(favorites: [A.library[0], A.all[3]])
        #expect(shown(s) == shown(without))
        #expect(s.tracks(in: A.own("Aja", "Steely Dan").id) == without.tracks(in: A.own("Aja", "Steely Dan").id))
        #expect(s.tracks(in: A.blue.id) == without.tracks(in: A.blue.id))
        // With Jason's song: one more album, each other album's songs the same.
        let with = state()
        #expect(with.albums.count == without.albums.count + 1)
        for album in without.albums { #expect(with.tracks(in: album.id) == without.tracks(in: album.id)) }
    }

    @Test func nothingElseChanges() {
        // Favorite Songs without and with Jason's song.
        let before = state(favorites: [A.library[0], A.all[3]])
        let after = state()
        #expect(after.shuffleTarget == Playlist.allSongsID && before.shuffleTarget == after.shuffleTarget)
        for s in [before, after] { #expect(s.tracks(in: Playlist.allSongsID) == A.all) }  // the Songs list and its queue
        #expect(before.rows(for: Frame(screen: .tracks(playlist: Playlist.allSongsID)))
            == after.rows(for: Frame(screen: .tracks(playlist: Playlist.allSongsID))))
        #expect(before.aboutCounts.songs == after.aboutCounts.songs)
        #expect(before.artistRows == after.artistRows)  // Artists (step E reads the All list)
        #expect(!after.artistRows.contains { $0.name == "Soloist" })
        #expect(before.tracks(in: Playlist.likedSongsID).count + 1 == after.tracks(in: Playlist.likedSongsID).count)
        #expect(before.rows(for: Frame(screen: .playlists)) == after.rows(for: Frame(screen: .playlists)))
    }

    @Test func libraryOnlyChangesNothing() {
        var s = playingFromFavorites()
        s.songsScope = .libraryOnly
        var without = A().state(platform: .phone)
        without.songsScope = .libraryOnly
        #expect(shown(s) == shown(without) && !shown(s).contains("Etudes / Soloist"))
        #expect(s.coverTapAlbum == nil)  // as today: the cover takes no tap
        // No Favorite Songs read for the albums either.
        var menu = state(allRead: false)
        menu.songsScope = .libraryOnly
        menu.library.removeAll { $0.id == Playlist.likedSongsID }; menu.loadedTracks.remove(Playlist.likedSongsID)
        menu.top.sel = menu.rows(for: menu.top).firstIndex(of: .albums) ?? -1
        let fx = send(&menu, .select)
        #expect(!fx.contains { if case .readArtTracks = $0 { true } else { false } })
    }

    @Test func favoriteSongsIsReadWithTheAllListAndItsAnswerKeepsTheSelection() {
        var s = A().state(allRead: false, platform: .phone)
        s.top.sel = s.rows(for: s.top).firstIndex(of: .albums) ?? -1
        let fx = send(&s, .select)
        let reads = fx.compactMap { if case .readArtTracks(let token, let id) = $0 { (token, id) } else { nil } }
        #expect(reads.map(\.1) == [Playlist.likedSongsID, Playlist.allSongsID])
        send(&s, .artTracksRead(token: reads[1].0, playlist: Playlist.allSongsID, tracks: A.all))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .album(A.queen.id)) ?? -1  // Greatest Hits by Queen
        send(&s, .artTracksRead(token: reads[0].0, playlist: Playlist.likedSongsID, tracks: Self.favorites))
        #expect(shown(s).contains("Etudes / Soloist"))
        #expect(s.rows(for: s.top)[s.top.sel] == .album(A.queen.id))  // the same album stays selected
        // Read again when old, as the All list; offline, not at all.
        var old = state()
        old.top.sel = old.rows(for: old.top).firstIndex(of: .albums) ?? -1
        #expect(send(&old, .select, now: 100 + staleAfter + 1).contains(.refreshTracks(playlist: Playlist.likedSongsID)))
        var offline = A().state(allRead: false, platform: .phone)
        offline.offline = true
        offline.top.sel = offline.rows(for: offline.top).firstIndex(of: .albums) ?? -1
        #expect(!send(&offline, .select).contains { if case .readArtTracks(_, Playlist.likedSongsID) = $0 { true } else { false } })
    }

    @Test func beforeTheAllListFavoriteSongsAddsNoAlbum() {
        // As the playlist songs: no album from outside the library until the All list is read.
        let s = state(allRead: false)
        #expect(!shown(s).contains("Etudes / Soloist") && s.outsideTracks.isEmpty)
    }
}

/// Codex on #1349: an account whose only songs are in Favorite Songs: the All list was read and
/// is empty, so the albums come from Favorite Songs alone.
@Suite struct FavoritesAlbumsEmptyAllTests {
    typealias F = FavoritesAlbumsTests

    /// No library songs, the All list read and empty, Favorite Songs with Jason's song.
    func onlyFavorites(allRead: Bool = true) -> AppState {
        var s = F().state(favorites: [F.onlyFavorite], allRead: false)
        s.library.removeAll { $0.id == Playlist.libraryID }
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: []))
        if allRead {
            s.library.append(Playlist(id: Playlist.allSongsID, name: "", tracks: []))
            s.loadedTracks.insert(Playlist.allSongsID); s.readAt[Playlist.allSongsID] = 100
        }
        return s
    }

    @Test func anEmptyAllListStillGivesTheFavoriteSongsAlbums() {
        var s = onlyFavorites()
        #expect(F().shown(s) == ["Etudes / Soloist"])
        s.words.coverOpensAlbum = true
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: F.onlyFavorite.id)
        s.stack = [Frame(screen: .main), Frame(screen: .tracks(playlist: Playlist.likedSongsID)), Frame(screen: .now)]
        #expect(s.coverTapAlbum?.id == F.etudes.id)
    }

    @Test func beforeTheAllListIsReadStillNoEntry() {
        let s = onlyFavorites(allRead: false)
        #expect(F().shown(s).isEmpty && s.outsideTracks.isEmpty)
    }
}
