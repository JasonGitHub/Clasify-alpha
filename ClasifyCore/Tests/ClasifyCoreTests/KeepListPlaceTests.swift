import Testing
@testable import ClasifyCore

/// `keepSelection`: a list keeps its place when a quiet reread lands. The fault
/// hunt of 12-30 found two faults: a list under another screen moved by the row count of the screen on top, and
/// the second copy of a song in a playlist gave its selection to the first copy.
@Suite struct KeepListPlaceTests {
    typealias A = AlbumsFromAllTests
    static let list = "applemusic:playlist:1"
    static let lists = (0..<30).map { Playlist(id: "applemusic:playlist:\($0)", name: "L\($0)", tracks: [], trackCount: 3) }
    static let artists = (0..<30).map { Playlist(id: "applemusic:artist:\(10 + $0)", name: "A\(10 + $0)", tracks: []) }

    func phone() -> AppState {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true; s.service = .appleMusic
        s.stack = [Frame(screen: .main)]
        s.refreshing = [AppState.readKey(.playlists), AppState.artistsKey]
        send(&s, .playlistsRefreshed(Self.lists), .artistsRefreshed(Self.artists))
        return s
    }

    /// Puts `screen` under `top` with `sel` and `off`, lands `reread`, and goes back with MENU.
    func back(to screen: Screen, under top: Screen, sel: Int, off: Int, in state: AppState, reread: Action) -> Frame {
        var s = state
        s.stack = [Frame(screen: .main), Frame(screen: screen), Frame(screen: top)]
        s.stack[1].sel = sel; s.stack[1].off = off
        s.refreshing = [AppState.readKey(.playlists), AppState.artistsKey, Playlist.libraryID]
        send(&s, reread)
        #expect(s.top.screen == top)
        send(&s, .menu)
        #expect(s.top.screen == screen)
        return s.top
    }

    // MARK: a list under another screen

    @Test(arguments: [(8, 0), (14, 10), (14, 6), (29, 21)])
    func playlistsAndArtistsKeepTheirPlaceUnderTheirSongs(sel: Int, off: Int) {
        let s = phone()
        let lists = back(to: .playlists, under: .tracks(playlist: Self.list), sel: sel, off: off, in: s, reread: .playlistsRefreshed(Self.lists))
        #expect((lists.sel, lists.off) == (sel, off), "Playlists")
        let artists = back(to: .artists, under: .tracks(playlist: "applemusic:artist:10"), sel: sel, off: off, in: s, reread: .artistsRefreshed(Self.artists))
        #expect((artists.sel, artists.off) == (sel, off), "Artists")
    }

    /// Rows that come in or leave above move the place with the selected row.
    @Test func aCoveredListMovesOnlyWithItsRow() {
        let s = phone(), top = Screen.tracks(playlist: "applemusic:artist:10")
        let new = Playlist(id: "applemusic:artist:01", name: "A01", tracks: [])
        let more = back(to: .artists, under: top, sel: 14, off: 6, in: s, reread: .artistsRefreshed([new] + Self.artists))
        #expect((more.sel, more.off) == (15, 7))
        let fewer = back(to: .artists, under: top, sel: 14, off: 6, in: s, reread: .artistsRefreshed(Array(Self.artists.dropFirst(2))))
        #expect((fewer.sel, fewer.off) == (12, 4))
        // The end of the list left: the last row, at the bottom of a full screen.
        let short = back(to: .artists, under: top, sel: 29, off: 21, in: s, reread: .artistsRefreshed(Array(Self.artists.prefix(20))))
        #expect((short.sel, short.off) == (19, 11))
    }

    @Test func anArtistsAlbumsKeepTheirPlaceUnderAnAlbum() {
        let id = ArtistAlbumsTests.joni
        let songs = (10..<40).map { A.song("j\($0)", "Joni Mitchell", A.album("l.j\($0)", "J\($0)", "Joni Mitchell"), 1) }
        let s = ArtistAlbumsTests().state(more: songs, lists: [])
        let frame = back(to: .artistAlbums(artist: id), under: .tracks(playlist: songs[0].album?.id ?? ""), sel: 12, off: 4,
                         in: s, reread: .tracksRefreshed(playlist: Playlist.libraryID, tracks: A.library + songs))
        #expect((frame.sel, frame.off) == (12, 4))
    }

    @Test func eachScreenHasItsOwnRowCountWhateverIsOnTop() {
        var s = phone()
        let screens: [(Screen, Int)] = [(.playlists, visibleRows), (.artists, visibleRows), (.albums, s.features.twoLineRows),
                                        (.tracks(playlist: Self.list), s.features.twoLineRows), (.albumPanel(album: "a"), panelRows),
                                        (.search, searchRows), (.activation, trackRows)]
        for (screen, rows) in screens {
            s.stack = [Frame(screen: .main), Frame(screen: screen)]
            #expect(s.shownRows == rows && s.shownRows(on: screen) == rows, "\(screen) on top")
            s.stack.append(Frame(screen: .now))
            #expect(s.shownRows(on: screen) == rows, "\(screen) under Now Playing")
        }
    }

    // MARK: the same song twice

    static func song(_ i: Int) -> Track { Track(id: "applemusic:song:\(i)", title: "S\(i)", artist: "A", duration: 100) }

    /// The playlist `songs` on `screen` with row `sel` selected, after a reread gives `new`.
    func reread(_ songs: [Int], sel: Int, new: [Int], screen: Screen = .tracks(playlist: Self.list)) -> Frame {
        var s = phone()
        s.stack = [Frame(screen: .main), Frame(screen: screen, loading: true, token: 5)]
        send(&s, .tracksLoaded(token: 5, playlist: Self.list, tracks: songs.map(Self.song)))
        s.top.sel = sel; s.top.off = max(0, sel - s.shownRows + 1)
        s.refreshing = [Self.list]
        send(&s, .tracksRefreshed(playlist: Self.list, tracks: new.map(Self.song)))
        return s.top
    }

    @Test(arguments: [Screen.tracks(playlist: Self.list), .albumPanel(album: Self.list)])
    func eachCopyOfASongStaysSelected(screen: Screen) {
        let songs = Array(0..<20) + [1, 5, 1]
        for sel in [1, 20, 21, 22] {
            let frame = reread(songs, sel: sel, new: songs, screen: screen)
            #expect((frame.sel, frame.off) == (sel, max(0, sel - 5)), "row \(sel)")
        }
    }

    @Test func aCopyMovesWithItsRow() {
        #expect(reread([1, 2, 1, 3], sel: 2, new: [9, 1, 2, 1, 3]).sel == 3)  // a song came in above
        #expect(reread([7, 7, 3], sel: 1, new: [4, 7, 7, 3]).sel == 2)  // two copies side by side
        #expect(reread([0, 1, 2, 1], sel: 3, new: [1, 2, 1]).sel == 2)  // a song above left
        #expect(reread([1, 2, 1], sel: 2, new: [1, 2, 1, 1]).sel == 2)  // one more copy at the end
    }

    @Test func aCopyThatLeftGivesTheLastOneThatIsThere() {
        #expect(reread([1, 2, 3, 1], sel: 3, new: [1, 2, 3]).sel == 0)
        #expect(reread([1, 2, 3, 1], sel: 3, new: [2, 3, 1]).sel == 2)
        #expect(reread([1, 2, 3, 1], sel: 3, new: [2, 3]).sel == 1)  // none left: the same place, as before
    }
}
