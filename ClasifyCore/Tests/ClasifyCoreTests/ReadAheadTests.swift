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
        var s = launched()
        s.coverFlowShows = .albumsOnly  // Cover Flow without the playlists: today's order (CLA-247)
        #expect(s.features.readAhead && !Features(.mac).readAhead && !Features(.macStore).readAhead)
        #expect(quietRead(send(&s, .tick)) == Playlist.libraryID)  // Albums
        #expect(quietRead(send(&s, .tick)) == nil)  // one at a time
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.libraryID, tracks: Self.songs)))
            == Playlist.allSongsID)  // Songs, with the Songs setting All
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
    /// right after Albums, before the big Songs read; then Songs, then the artists.
    @Test func withPlaylistsInCoverFlowThePlaylistListReadsBeforeSongs() {
        var s = launched()
        #expect(s.words.coverFlowPlaylists && s.coverFlowShows == .all)
        #expect(quietRead(send(&s, .tick)) == Playlist.libraryID)  // Albums
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.libraryID, tracks: Self.songs)))
            == AppState.readKey(.playlists))
        #expect(quietRead(send(&s, .playlistsRefreshed([Self.playlist]))) == Playlist.allSongsID)  // Songs
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.allSongsID, tracks: Self.songs)))
            == AppState.artistsKey)
        #expect(quietRead(send(&s, .artistsRefreshed([]))) == nil)
    }

    /// CLA-247 (build 36): the cause. The playlist list reads only after the Albums read has
    /// answered, and a Cover Flow opened while it reads opens at once with the albums only; the
    /// playlists come in after the open and change the side covers.
    @Test func coverFlowOpenedWhileThePlaylistListReadsShowsTheAlbumsOnlyFirst() {
        var s = launched()
        let album = Album(id: "applemusic:album:l.a", name: "Parcels", artist: "Parcels")
        let songs = Self.songs.map { var t = $0; t.album = album; return t }
        #expect(quietRead(send(&s, .tick)) == Playlist.libraryID)  // Albums first
        #expect(!s.refreshing.contains(AppState.readKey(.playlists)))  // the playlist list waits
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.libraryID, tracks: songs)))
            == AppState.readKey(.playlists))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .coverFlow) ?? -1
        send(&s, .select)
        #expect(s.top.screen == .coverFlow && !s.top.loading)  // no wait for the playlist list
        #expect(s.coverFlowAlbums.map(\.name) == ["Parcels"])
        send(&s, .playlistsRefreshed([Self.playlist]))
        #expect(s.coverFlowAlbums.map(\.name) == ["P", "Parcels"])  // the covers change under the open Cover Flow
    }

    @Test func theLibraryOnlySettingReadsTheLibrarySongs() {
        var s = launched()
        s.coverFlowShows = .albumsOnly  // today's order: Songs right after Albums (CLA-247)
        s.songsScope = .libraryOnly
        send(&s, .tick)
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.libraryID, tracks: Self.songs)))
            == Playlist.songsID)
    }

    @Test func theMacReadsNothingAhead() {
        var s = launched(.mac)
        #expect(quietRead(send(&s, .tick)) == nil && s.artReads.isEmpty && s.refreshing.isEmpty)
        var store = launched(.macStore)
        #expect(quietRead(send(&store, .tick)) == nil)
    }

    @Test func aFailedReadIsSilentAndSkipped() {
        var s = launched()
        s.coverFlowShows = .albumsOnly  // today's order: Songs right after Albums (CLA-247)
        send(&s, .tick)
        // Albums fails: no toast, no error look, the next list reads, Albums is not tried again.
        #expect(quietRead(send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.libraryID, tracks: nil)))
            == Playlist.allSongsID)
        #expect(s.toast.isEmpty && !s.top.error && !s.top.loading && s.top.screen == .main)
        send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.allSongsID, tracks: nil))
        send(&s, .playlistsRefreshed(nil), .artistsRefreshed(nil))
        #expect(quietRead(send(&s, .tick)) == nil && s.toast.isEmpty)
        // The normal first open still loads Albums.
        s.top.sel = s.rows(for: s.top).firstIndex(of: .albums) ?? -1
        #expect(send(&s, .select).contains { if case .fetchTracks(_, Playlist.libraryID) = $0 { true } else { false } })
    }

    @Test func itWaitsForSetupTheSignInTheNetworkAndOtherReads() {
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
        var s = launched()
        send(&s, .tick)
        send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.libraryID, tracks: nil))  // skipped
        #expect(s.readAheadBox.value.skipped.contains(Playlist.libraryID))
        send(&s, .expire)  // the session ended: signed out
        #expect(!s.signedIn && s.readAheadBox.value.skipped.isEmpty)
    }
}
