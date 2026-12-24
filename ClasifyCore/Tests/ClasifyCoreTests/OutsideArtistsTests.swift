import Testing
@testable import ClasifyCore

/// CLA-250 step E: with the Library setting All (Apple Music), Artists also lists the artists of
/// playlist songs that are not in the library (`artistRows`, `outsideArtistSongs`).
@Suite struct OutsideArtistsTests {
    typealias A = AlbumsFromAllTests
    static let libraryArtists = ["Joni Mitchell", "Queen", "Duran Duran"].enumerated().map { i, name in
        Playlist(id: "applemusic:artist:\(i)", name: name, tracks: [])
    }
    static let steelyDan = Playlist.outsideArtistID("Steely Dan")
    static let abba = Playlist.outsideArtistID("ABBA")

    /// `AlbumsFromAllTests.state` with the library's artists read.
    func state(allRead: Bool = true) -> AppState {
        var s = AlbumsFromAllTests().state(allRead: allRead)
        s.artists = Self.libraryArtists.sorted { Playlist.nameOrder($0.name, $1.name) }
        s.artistsLoaded = true
        return s
    }
    func names(_ s: AppState) -> [String] { s.artistRows.map(\.name) }

    @Test func withAllArtistsAlsoListThePlaylistSongsArtists() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withAllArtistsAlsoListThePlaylistSongsArtists") }

        let s = state()
        // Joni Mitchell and Duran Duran have playlist songs too, but show once: they are in the library.
        #expect(names(s) == ["ABBA", "Duran Duran", "Joni Mitchell", "Queen", "Steely Dan"])
        #expect(s.rows(for: Frame(screen: .artists)).contains(.artist(Self.steelyDan)))
        #expect(s.listName(Self.steelyDan) == "Steely Dan")
        // Its songs: the All list's, in artist order (album, then track number).
        #expect(s.tracks(in: Self.steelyDan).map(\.id) == ["applemusic:song:aja1", "applemusic:song:aja2"])
    }

    @Test func libraryOnlySpotifyAndUnreadArtistsKeepTheLibraryArtists() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) libraryOnlySpotifyAndUnreadArtistsKeepTheLibraryArtists") }

        var s = state()
        s.songsScope = .libraryOnly
        #expect(names(s) == ["Duran Duran", "Joni Mitchell", "Queen"])
        #expect(s.tracks(in: Self.steelyDan).isEmpty)
        var spotify = state()
        spotify.words = .spotify
        #expect(spotify.artistRows == spotify.artists)
        var unread = state()
        unread.artists = []; unread.artistsLoaded = false
        #expect(unread.artistRows.isEmpty)  // no outside artist before the library's: none shows twice
    }

    @Test func artistsReadTheAllListQuietlyAndKeepTheSelection() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) artistsReadTheAllListQuietlyAndKeepTheSelection") }

        var s = state(allRead: false)
        s.readAt[AppState.artistsKey] = 100
        s.top.sel = s.rows(for: s.top).firstIndex(of: .artists) ?? -1
        let fx = send(&s, .select)
        #expect(s.top.screen == .artists && !s.top.loading)
        #expect(fx.contains(.readArtTracks(token: s.artTok, playlist: Playlist.allSongsID)))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .artist("applemusic:artist:1")) ?? -1  // Queen
        #expect(s.top.sel == 2)
        send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.allSongsID, tracks: A.all))
        #expect(names(s).count == 5)
        #expect(s.rows(for: s.top)[s.top.sel] == .artist("applemusic:artist:1") && s.top.sel == 3)  // no jump
    }

    @Test func anOpenedOutsideArtistFollowsTheAllList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOpenedOutsideArtistFollowsTheAllList") }

        var s = state()
        s.library.append(Playlist(id: Self.steelyDan, name: "", tracks: s.tracks(in: Self.steelyDan)))
        s.loadedTracks.insert(Self.steelyDan); s.readAt[Self.steelyDan] = 100
        // A reread with one song less: the artist's screen follows it.
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: A.all.filter { $0.id != "applemusic:song:aja2" }))
        #expect(s.tracks(in: Self.steelyDan).map(\.id) == ["applemusic:song:aja1"])
        // The artist left the playlists: no row, no songs, read again at its next open.
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: A.all.filter { $0.artist != "Steely Dan" }))
        #expect(!names(s).contains("Steely Dan") && s.tracks(in: Self.steelyDan).isEmpty)
        #expect(!s.loadedTracks.contains(Self.steelyDan))
        // Back again: its songs again.
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: A.all))
        #expect(names(s).contains("Steely Dan") && s.tracks(in: Self.steelyDan).count == 2)
    }

    /// Codex on #763: a playing song of an opened outside artist that leaves the All list keeps
    /// its details for Now Playing.
    @Test func aPlayingSongThatLeavesAnOutsideArtistKeepsItsDetails() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlayingSongThatLeavesAnOutsideArtistKeepsItsDetails") }

        var s = state()
        s.library.append(Playlist(id: Self.steelyDan, name: "", tracks: s.tracks(in: Self.steelyDan)))
        s.loadedTracks.insert(Self.steelyDan); s.readAt[Self.steelyDan] = 100
        s.current = TrackRef(playlist: Self.steelyDan, track: "applemusic:song:aja2")
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: A.all.filter { $0.id != "applemusic:song:aja2" }))
        #expect(s.tracks(in: Self.steelyDan).map(\.id) == ["applemusic:song:aja1"])
        #expect(s.current.flatMap { s.track($0) }?.title == "aja2")
    }

    @Test func theKeptArtistRowsFollowTheArtistsRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theKeptArtistRowsFollowTheArtistsRead") }

        var s = state()
        #expect(names(s).count == 5)
        s.artists.append(Playlist(id: "applemusic:artist:9", name: "Steely Dan", tracks: []))  // now in the library
        #expect(names(s).filter { $0 == "Steely Dan" }.count == 1 && !s.artistRows.contains { $0.id == Self.steelyDan })
        s.library = []  // log out
        s.artists = []; s.artistsLoaded = false
        #expect(s.artistRows.isEmpty)
    }

    /// Codex on #763: one row for two spellings (case, accents), and its songs have both. The kept
    /// by-artist list follows the All list.
    @Test func anOutsideArtistHasTheSongsOfEverySpelling() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOutsideArtistHasTheSongsOfEverySpelling") }

        var s = state()
        let album = A.own("Lemonade", "Beyoncé")
        let songs = [A.song("bey1", "Beyoncé", album, 1), A.song("bey2", "beyonce", album, 2)]
        #expect(s.tracks(in: Playlist.outsideArtistID("Beyoncé")).isEmpty)  // kept by-artist list, made before the change
        s.library[s.library.firstIndex { $0.id == Playlist.allSongsID }!].tracks = A.all + songs
        #expect(names(s).filter { $0.lowercased().hasPrefix("beyonc") } == ["Beyoncé"])
        #expect(s.tracks(in: Playlist.outsideArtistID("Beyoncé")).map(\.id) == ["applemusic:song:bey1", "applemusic:song:bey2"])
    }

    @Test func outsideArtistIDsRoundTrip() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) outsideArtistIDsRoundTrip") }

        #expect(Playlist.outsideArtistName(Self.abba) == "ABBA")
        #expect(Playlist.isArtistID(Self.abba) && Playlist.isHidden(Self.abba))
        #expect(Playlist.outsideArtistName("applemusic:artist:123") == nil)
    }
}
