import Testing
@testable import ClasifyCore

/// CLA-202 (Jason 19:46 JST 12-12): on the phone, the main lists are read quietly after launch,
/// so their first open shows rows at once (`Features.readAhead`, `readAheads`).
@Suite struct ReadAheadTests {
    static let playlist = Playlist(id: "applemusic:playlist:p", name: "P", tracks: [])
    static let songs = (0..<3).map { Track(id: "applemusic:song:\($0)", title: "S\($0)", artist: "a", duration: 30) }

    /// Signed in on Apple Music, set up, on the main menu.
    func launched(_ platform: Platform = .phone) -> AppState {
        var s = AppState(platform: platform)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        return s
    }

    func quietRead(_ fx: [Effect]) -> String? {
        for e in fx {
            switch e {
            case .readArtTracks(_, let id): return id
            case .refreshPlaylists: return AppState.readKey(.playlists)
            case .refreshArtists: return AppState.artistsKey
            default: continue
            }
        }
        return nil
    }

    @Test func thePhoneReadsTheMainListsOneAtATimeAfterLaunch() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneReadsTheMainListsOneAtATimeAfterLaunch") }

        var s = launched()
        s.coverFlowShows = .albumsOnly  // Cover Flow without the playlists: today's order (CLA-247)
        #expect(s.features.readAhead && !Features(.mac).readAhead && !Features(.macStore).readAhead)
        let start = send(&s, .tick)
        #expect(quietRead(start) == Playlist.libraryID)  // Albums
        #expect(start.contains(.readArtTracks(token: s.artTok, playlist: Playlist.allSongsID)))  // CLA-335: and Songs (All)
        #expect(quietRead(send(&s, .tick)) == nil)  // no more
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok - 1, playlist: Playlist.libraryID, tracks: Self.songs)))
            == nil)  // waits for Songs
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.allSongsID, tracks: Self.songs)))
            == AppState.readKey(.playlists))
        #expect(quietRead(send(&s, .playlistsRefreshed([Self.playlist]))) == AppState.artistsKey)
        #expect(quietRead(send(&s, .artistsRefreshed([]))) == nil)  // done: no playlist's songs
        #expect(quietRead(send(&s, .tick)) == nil)
        // The lists count as read: Songs, Playlists and Artists open with rows and no read.
        #expect(s.isLoaded(.tracks(playlist: Playlist.allSongsID)) && s.isLoaded(.albums))
        #expect(s.playlistsLoaded && s.artistsLoaded)
        s.top.sel = s.rows(for: s.top).firstIndex(of: .songs) ?? -1
        let open = send(&s, .select)
        #expect(!open.contains { if case .fetchTracks = $0 { true } else { false } } && !s.top.loading)
        #expect(s.rows(for: s.top).count == 3)
        #expect(s.toast.isEmpty)
    }

    /// CLA-247: with the playlists in Cover Flow (Apple Music, "All"), the playlist list reads
    /// together with Albums (build 36), before the big Songs read; then Songs, then the artists.
    @Test func withPlaylistsInCoverFlowThePlaylistListReadsWithAlbums() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withPlaylistsInCoverFlowThePlaylistListReadsWithAlbums") }

        var s = launched()
        #expect(s.words.coverFlowPlaylists && s.coverFlowShows == .all)
        let start = send(&s, .tick)
        #expect(start.contains(.refreshPlaylists) && quietRead(start) == Playlist.libraryID)  // Albums and the list
        #expect(start.contains(.readArtTracks(token: s.artTok, playlist: Playlist.allSongsID)))  // CLA-335: and Songs (All)
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok - 1, playlist: Playlist.libraryID, tracks: Self.songs))) == nil)
        #expect(quietRead(send(&s, .playlistsRefreshed([Self.playlist]))) == nil)  // Songs still reads
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.allSongsID, tracks: Self.songs)))
            == AppState.artistsKey)
        #expect(quietRead(send(&s, .artistsRefreshed([]))) == nil)
    }

    // MARK: CLA-247 (build 36): Cover Flow waits for the playlist list

    static let parcels = Album(id: "applemusic:album:l.a", name: "Parcels", artist: "Parcels")
    static let albumSongs = songs.map { var t = $0; t.album = parcels; return t }

    /// The library's albums are read; the playlist list is not. The All list (CLA-250) is read
    /// when `allRead`, so these tests wait for the playlist list only (CLA-335 waits for both).
    func albumsRead(_ platform: Platform = .phone, allRead: Bool = true) -> AppState {
        var s = launched(platform)
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: Self.albumSongs))
        s.loadedTracks.insert(Playlist.libraryID); s.readAt[Playlist.libraryID] = 100
        if allRead { allListRead(&s) }
        return s
    }

    func allListRead(_ s: inout AppState) {
        s.library.append(Playlist(id: Playlist.allSongsID, name: "", tracks: Self.albumSongs))
        s.loadedTracks.insert(Playlist.allSongsID); s.readAt[Playlist.allSongsID] = 100
    }

    /// At 1000 s, so the open's own read of the old playlist list starts (`staleAfter`).
    @discardableResult func openCoverFlow(_ s: inout AppState, now: Double = 1000) -> [Effect] {
        s.top.sel = s.rows(for: s.top).firstIndex(of: .coverFlow) ?? -1
        return send(&s, .select, now: now)
    }

    @Test func coverFlowWaitsForThePlaylistListThenOpensWithThem() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowWaitsForThePlaylistListThenOpensWithThem") }

        var s = albumsRead()
        #expect(openCoverFlow(&s).contains(.refreshPlaylists))
        #expect(s.top.screen == .coverFlow && s.top.loading && s.coverFlowHoldAt == 1000)  // the row's loading look
        #expect(!s.tickDue(at: 1001.4) && s.tickDue(at: 1001.5))
        send(&s, .tick, now: 1001)
        #expect(s.top.loading)
        send(&s, .playlistsRefreshed([Self.playlist]), now: 1001.2)
        #expect(!s.top.loading && s.coverFlowHoldAt == nil)
        #expect(s.coverFlowAlbums.map(\.name) == ["P", "Parcels"])  // the playlists are there at the first draw
    }

    @Test func coverFlowWaitsNoLongerThanItsLimit() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowWaitsNoLongerThanItsLimit") }

        var s = albumsRead()
        openCoverFlow(&s)
        send(&s, .tick, now: 1001.5)
        #expect(!s.top.loading && s.coverFlowHoldAt == nil && s.coverFlowAlbums.map(\.name) == ["Parcels"])
        let middle = s.coverFlowAlbums[s.top.sel].id
        send(&s, .playlistsRefreshed([Self.playlist]), now: 1002)  // late: joins with no jump
        #expect(s.top.screen == .coverFlow && s.coverFlowAlbums[s.top.sel].id == middle)
    }

    @Test func aFailedPlaylistListOpensCoverFlowAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedPlaylistListOpensCoverFlowAtOnce") }

        var s = albumsRead()
        openCoverFlow(&s)
        send(&s, .playlistsRefreshed(nil), now: 1000.3)
        #expect(s.top.screen == .coverFlow && !s.top.loading && !s.top.error && s.coverFlowHoldAt == nil)
    }

    /// Codex on #753: the connection drops during the wait; the albums are read, so Cover Flow
    /// opens with them, not with the offline look.
    @Test func aConnectionLostDuringTheWaitStillOpensTheReadAlbums() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aConnectionLostDuringTheWaitStillOpensTheReadAlbums") }

        var s = albumsRead()
        openCoverFlow(&s)
        s.offline = true
        send(&s, .tick, now: 1001.5)
        #expect(s.top.screen == .coverFlow && !s.top.loading && !s.top.error && s.coverFlowAlbums.map(\.name) == ["Parcels"])
        var failed = albumsRead()
        openCoverFlow(&failed)
        failed.offline = true
        send(&failed, .playlistsRefreshed(nil), now: 1000.4)
        #expect(!failed.top.loading && !failed.top.error)
    }

    @Test func coverFlowWaitsForTheAlbumsAndTheListWhenNeitherIsRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowWaitsForTheAlbumsAndTheListWhenNeitherIsRead") }

        var s = launched()
        allListRead(&s)  // CLA-335: the All list's wait has its own tests
        openCoverFlow(&s)
        #expect(s.top.loading && s.coverFlowHoldAt != nil)
        let token = s.top.token
        send(&s, .tracksLoaded(token: token, playlist: Playlist.libraryID, tracks: Self.albumSongs), now: 1000.5)
        #expect(s.top.loading)  // the albums are in; the list is not
        send(&s, .playlistsRefreshed([Self.playlist]), now: 1000.8)
        #expect(!s.top.loading && s.coverFlowAlbums.map(\.name) == ["P", "Parcels"])
    }

    @Test func coverFlowNeverWaitsOnSpotifyWithAlbumsOnlyOrForAReread() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowNeverWaitsOnSpotifyWithAlbumsOnlyOrForAReread") }

        var spotify = launched()
        spotify.service = .spotify; spotify.words = .spotify
        spotify.library.append(Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: Self.albumSongs))
        spotify.loadedTracks.insert(Playlist.likedSongsID); spotify.readAt[Playlist.likedSongsID] = 100
        openCoverFlow(&spotify)
        #expect(spotify.top.screen == .coverFlow && !spotify.top.loading && spotify.coverFlowHoldAt == nil)
        var albumsOnly = albumsRead()
        albumsOnly.coverFlowShows = .albumsOnly
        openCoverFlow(&albumsOnly)
        #expect(!albumsOnly.top.loading && albumsOnly.coverFlowHoldAt == nil)
        var reread = albumsRead()
        reread.playlistsLoaded = true  // read before in this session; now old
        #expect(openCoverFlow(&reread, now: 10_000).contains(.refreshPlaylists))
        #expect(!reread.top.loading && reread.coverFlowHoldAt == nil)
    }

    @Test func menuWhileCoverFlowWaitsGoesBackAndTheWaitEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) menuWhileCoverFlowWaitsGoesBackAndTheWaitEnds") }

        var s = albumsRead()
        openCoverFlow(&s)
        send(&s, .menu, now: 1000.2)
        #expect(s.top.screen == .main)
        send(&s, .playlistsRefreshed([Self.playlist]), now: 1000.5)
        #expect(s.top.screen == .main && s.coverFlowHoldAt == nil)
    }

    @Test func theLibraryOnlySettingReadsTheLibrarySongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLibraryOnlySettingReadsTheLibrarySongs") }

        var s = launched()
        s.coverFlowShows = .albumsOnly  // today's order: Songs right after Albums (CLA-247)
        s.songsScope = .libraryOnly
        send(&s, .tick)
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.libraryID, tracks: Self.songs)))
            == Playlist.songsID)
    }

    @Test func theMacReadsNothingAhead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacReadsNothingAhead") }

        var s = launched(.mac)
        #expect(quietRead(send(&s, .tick)) == nil && s.artReads.isEmpty && s.refreshing.isEmpty)
        var store = launched(.macStore)
        #expect(quietRead(send(&store, .tick)) == nil)
    }

    @Test func aFailedReadIsSilentAndSkipped() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedReadIsSilentAndSkipped") }

        var s = launched()
        s.coverFlowShows = .albumsOnly  // today's order: Songs right after Albums (CLA-247)
        send(&s, .tick)  // Albums and Songs (All, CLA-335)
        // Albums fails: no toast, no error look, the next list reads, Albums is not tried again.
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok - 1, playlist: Playlist.libraryID, tracks: nil)))
            == nil)  // Songs still reads
        #expect(s.toast.isEmpty && !s.top.error && !s.top.loading && s.top.screen == .main)
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.allSongsID, tracks: nil)))
            == AppState.readKey(.playlists))
        send(&s, .playlistsRefreshed(nil), .artistsRefreshed(nil))
        #expect(quietRead(send(&s, .tick)) == nil && s.toast.isEmpty)
        // The normal first open still loads Albums.
        s.top.sel = s.rows(for: s.top).firstIndex(of: .albums) ?? -1
        #expect(send(&s, .select).contains { if case .fetchTracks(_, Playlist.libraryID) = $0 { true } else { false } })
    }

    @Test func itWaitsForSetupTheSignInTheNetworkAndOtherReads() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) itWaitsForSetupTheSignInTheNetworkAndOtherReads") }

        var s = launched()
        s.setupDone = false
        #expect(quietRead(send(&s, .tick)) == nil)
        s = launched(); s.signedIn = false
        #expect(quietRead(send(&s, .tick)) == nil)
        s = launched(); s.offline = true
        #expect(quietRead(send(&s, .tick)) == nil)
        s = launched(); s.stack = [Frame(screen: .login)]
        #expect(quietRead(send(&s, .tick)) == nil)
        // A list that the person opens loads first; the read-ahead waits for it.
        s = launched()
        s.top.sel = s.rows(for: s.top).firstIndex(of: .playlists) ?? -1
        let open = send(&s, .select)
        #expect(s.top.loading && quietRead(open) == nil)
    }

    @Test func aSignOutStartsItAgainForTheNextAccount() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSignOutStartsItAgainForTheNextAccount") }

        var s = launched()
        send(&s, .tick)
        send(&s, .artTracksRead(token: s.artTok - 1, playlist: Playlist.libraryID, tracks: nil))  // skipped (the All read: artTok)
        #expect(s.readAheadBox.value.skipped.contains(Playlist.libraryID))
        send(&s, .expire)  // the session ended: signed out
        #expect(!s.signedIn && s.readAheadBox.value.skipped.isEmpty)
    }
}
