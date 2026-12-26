import Testing
@testable import ClasifyCore

/// CLA-406: an artist's albums change while the screen is open (a library read, Offline Mode):
/// the selected row stays, and the screen stays a list of albums.
@Suite struct ArtistAlbumsChangeTests {
    typealias A = AlbumsFromAllTests
    typealias T = ArtistAlbumsTests
    static let dan = OutsideArtistsTests.steelyDan
    static let blue2 = A.song("a1", "Joni Mitchell", A.album("l.ana", "Ana", "Joni Mitchell"), 1)  // before the others
    static let gaucho = A.song("g1", "Steely Dan", A.own("Gaucho", "Steely Dan"), 1)
    static let countdown = A.song("c1", "Steely Dan", A.own("AAA", "Steely Dan"), 1)  // before Aja

    /// Artists, then artist `id`'s albums, with the album `name` selected ("All" with nil).
    func open(_ id: String, on name: String?, more: [Track] = [], lists: [Track] = []) -> AppState {
        var s = T().state(more: more, lists: lists)
        for key in [Playlist.libraryID, Playlist.allSongsID, AppState.artistsKey] { s.readAt[key] = 100 }
        s.stack = [Frame(screen: .main), Frame(screen: .artists), Frame(screen: .artistAlbums(artist: id))]
        s.stack[1].sel = s.rows(for: s.stack[1]).firstIndex(of: .artist(id)) ?? -1
        if let name { s.top.sel = s.rows(for: s.top).firstIndex { row in if case .album(let a) = row { s.album(a)?.name == name } else { false } } ?? -1 }
        return s
    }
    /// The selected row: "All" or the album's name.
    func selected(_ s: AppState) -> String {
        let rows = s.rows(for: s.top)
        guard rows.indices.contains(s.top.sel) else { return "none" }
        return switch rows[s.top.sel] { case .artistSongs: "All"; case .album(let id): s.album(id)?.name ?? ""; default: "?" }
    }
    func count(_ s: AppState) -> Int { s.rows(for: s.top).count }
    func reread(_ s: inout AppState, _ list: String, _ tracks: [Track]) {
        s.refreshing.insert(list)
        send(&s, .tracksRefreshed(playlist: list, tracks: tracks))
    }

    // MARK: reads

    @Test func aLibraryRereadKeepsTheSelectedAlbum() {
        var s = open(T.joni, on: "Hejira", more: [T.hejira])
        #expect(s.top.sel == 2)
        reread(&s, Playlist.libraryID, A.library + [T.hejira, Self.blue2])
        #expect(selected(s) == "Hejira" && s.top.sel == 3 && count(s) == 4)
    }

    @Test func allStaysSelectedWhenAlbumsComeIn() {
        var s = open(T.joni, on: nil, more: [T.hejira])
        reread(&s, Playlist.libraryID, A.library + [T.hejira, Self.blue2])
        #expect(selected(s) == "All" && s.top.sel == 0 && count(s) == 4)
    }

    @Test func anAllListRereadKeepsTheSelectedAlbumOfAPlaylistOnlyArtist() {
        var s = open(Self.dan, on: "Gaucho", lists: [Self.gaucho])
        #expect(s.top.sel == 2)
        reread(&s, Playlist.allSongsID, A.all + [Self.gaucho, Self.countdown])
        #expect(selected(s) == "Gaucho" && s.top.sel == 3 && count(s) == 4)
    }

    /// The first read of Favorite Songs, quiet: its songs join the albums (#1340).
    @Test func aFirstQuietReadKeepsTheSelectedAlbum() {
        var s = open(T.joni, on: "Hejira", more: [T.hejira])
        s.artReads[Playlist.likedSongsID] = 7
        send(&s, .artTracksRead(token: 7, playlist: Playlist.likedSongsID, tracks: [A.song("x", "Someone", A.own("X", "Someone"), 1)]))
        #expect(s.loadedTracks.contains(Playlist.likedSongsID) && selected(s) == "Hejira" && s.top.sel == 2)
    }

    @Test func anAlbumThatLeftGivesTheSelectionToTheNearestRow() {
        var s = open(T.joni, on: "Hejira", more: [Self.blue2, T.hejira])
        #expect(s.top.sel == 3)
        reread(&s, Playlist.libraryID, A.library + [Self.blue2])
        #expect(s.top.sel == 2 && selected(s) == "Blue")
    }

    @Test func withFewerThanTwoAlbumsTheScreenStays() {
        var s = open(T.joni, on: "Hejira", more: [T.hejira])
        reread(&s, Playlist.libraryID, A.library)
        #expect(s.top.screen == .artistAlbums(artist: T.joni) && count(s) == 2 && selected(s) == "Blue")
    }

    @Test func anArtistsRereadKeepsTheSelection() {
        var s = open(T.joni, on: "Hejira", more: [T.hejira])
        s.refreshing.insert(AppState.artistsKey)
        send(&s, .artistsRefreshed(OutsideArtistsTests.libraryArtists))
        #expect(selected(s) == "Hejira")
        // The artist left: "All" only, and the selection is on it.
        s.refreshing.insert(AppState.artistsKey)
        send(&s, .artistsRefreshed(OutsideArtistsTests.libraryArtists.filter { $0.id != T.joni }))
        #expect(s.rows(for: s.top) == [.artistSongs(T.joni)] && s.top.sel == 0)
    }

    @Test func aPlaylistsRereadChangesNothing() {
        var s = open(T.joni, on: "Hejira", more: [T.hejira])
        let rows = s.rows(for: s.top)
        s.refreshing.insert(AppState.readKey(.playlists))
        send(&s, .playlistsRefreshed([Playlist(id: "applemusic:playlist:p", name: "Mix", tracks: [])]))
        #expect(s.rows(for: s.top) == rows && selected(s) == "Hejira")
    }

    @Test func theRowUnderASongListStaysToo() {
        var s = open(T.joni, on: "Hejira", more: [T.hejira])
        s.stack.append(Frame(screen: .tracks(playlist: "applemusic:album:l.hej")))
        reread(&s, Playlist.libraryID, A.library + [T.hejira, Self.blue2])
        s.stack.removeLast()  // as MENU
        #expect(selected(s) == "Hejira" && s.top.sel == 3)
    }

    // MARK: the All list reads again too

    @Test func aStaleLibraryReadsBothListsAgain() {
        var s = open(T.joni, on: nil)
        let fx = send(&s, .libraryStale, now: 1000)
        #expect(fx.contains(.refreshTracks(playlist: Playlist.libraryID)))
        #expect(fx.contains(.refreshTracks(playlist: Playlist.allSongsID)))
    }

    @Test func aLoginThatComesBackReadsTheAllList() {
        var s = open(T.joni, on: nil)
        s.signedIn = false; s.restoring = true
        s.readAt[Playlist.allSongsID] = nil
        let fx = send(&s, .restored(token: s.authAttempt, ok: true), now: 1000)
        #expect(fx.contains(.refreshTracks(playlist: Playlist.allSongsID)))
    }

    // MARK: Offline Mode

    @Test func offlineModeKeepsTheSelectedAlbumOrGoesToAll() {
        var s = open(T.joni, on: "Hejira", more: [Self.blue2, T.hejira])
        s.offlineSetting = true
        send(&s, .downloadedRead(DownloadedSet(songs: [T.hejira.id])))
        #expect(selected(s) == "Hejira" && s.top.sel == 1 && count(s) == 2)
        send(&s, .downloadedRead(DownloadedSet(songs: [Self.blue2.id])))
        #expect(selected(s) == "All" && s.top.sel == 0 && count(s) == 2)
        #expect(s.top.screen == .artistAlbums(artist: T.joni))
    }

    @Test func aResetKeepsTheTestSwitch() {
        var s = open(T.joni, on: nil)
        s.artistAlbumsOff = true
        send(&s, .reset)
        #expect(s.artistAlbumsOff && s.stack.allSatisfy { $0.screen.artistOfAlbums == nil })
    }
}
