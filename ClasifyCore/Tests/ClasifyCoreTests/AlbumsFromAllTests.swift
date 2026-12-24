import Testing
@testable import ClasifyCore

/// CLA-250: with the Library setting All (Apple Music), Albums and Cover Flow also show the
/// albums of the playlist songs that are not in the library (`albumsHaveAll`, `outsideTracks`).
@Suite struct AlbumsFromAllTests {
    static func album(_ id: String, _ name: String, _ artist: String) -> Album { Album(id: "applemusic:album:" + id, name: name, artist: artist) }
    /// A playlist song's own album: its title and artist (`AppleMusicReads.track`).
    static func own(_ name: String, _ artist: String) -> Album { album(name + "\u{1F}" + artist, name, artist) }
    static func song(_ id: String, _ artist: String, _ album: Album, _ number: Int? = nil) -> Track {
        Track(id: "applemusic:song:" + id, title: id, artist: artist, duration: 100, album: album, number: number)
    }

    static let blue = album("l.blue", "Blue", "Joni Mitchell")
    static let queen = album("l.gh", "Greatest Hits", "Queen")
    static let now80s = album("l.now", "Now 80s", "Various Artists")  // a compilation
    static let library = [
        song("b1", "Joni Mitchell", blue, 1),
        song("q1", "Queen", queen, 1),
        song("n1", "Duran Duran", now80s, 1),
    ]
    /// The All list: the library's songs, then songs that only playlists have.
    static let all = library + [
        song("aja2", "Steely Dan", own("Aja", "Steely Dan"), 2),
        song("aja1", "Steely Dan", own("Aja", "Steely Dan"), 1),
        song("b2", "Joni Mitchell", own("blue", "Joni Mitchell"), 2),  // joins Blue (case aside)
        song("n2", "Duran Duran", own("Now 80s", "Duran Duran"), 2),  // joins the compilation: its artist is on it
        song("abba", "ABBA", own("Greatest Hits", "ABBA"), 1),  // same title, another artist: its own album
    ]

    /// Signed in on the Mac's main menu with Apple Music, the library read, the All list `allRead`.
    func state(allRead: Bool = true, platform: Platform = .mac) -> AppState {
        var s = AppState(platform: platform)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: Self.library))
        s.loadedTracks.insert(Playlist.libraryID); s.readAt[Playlist.libraryID] = 100
        if allRead {
            s.library.append(Playlist(id: Playlist.allSongsID, name: "", tracks: Self.all))
            s.loadedTracks.insert(Playlist.allSongsID); s.readAt[Playlist.allSongsID] = 100
        }
        return s
    }

    func shown(_ s: AppState) -> [String] { s.albums.map { "\($0.name) / \($0.artist ?? "")" } }

    @Test func withAllAlbumsAlsoShowThePlaylistSongsAlbums() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withAllAlbumsAlsoShowThePlaylistSongsAlbums") }

        let s = state()
        #expect(s.albumsHaveAll)
        #expect(shown(s) == ["Aja / Steely Dan", "Blue / Joni Mitchell", "Greatest Hits / ABBA", "Greatest Hits / Queen", "Now 80s / Various Artists"])
        // An album partly in the library is one row, with its library songs only.
        #expect(s.tracks(in: Self.blue.id).map(\.id) == ["applemusic:song:b1"])
        #expect(s.tracks(in: Self.now80s.id).map(\.id) == ["applemusic:song:n1"])
        // An album from outside the library: its known songs, in track order, and its name.
        let aja = Self.own("Aja", "Steely Dan").id
        #expect(s.tracks(in: aja).map(\.id) == ["applemusic:song:aja1", "applemusic:song:aja2"])
        #expect(s.album(aja)?.name == "Aja" && s.coverFlowAlbums.contains { $0.id == aja })
    }

    @Test func libraryOnlyAndSpotifyKeepTheLibraryAlbumsOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) libraryOnlyAndSpotifyKeepTheLibraryAlbumsOnly") }

        var s = state()
        s.songsScope = .libraryOnly
        #expect(!s.albumsHaveAll)
        #expect(shown(s) == ["Blue / Joni Mitchell", "Greatest Hits / Queen", "Now 80s / Various Artists"])
        #expect(s.tracks(in: Self.own("Aja", "Steely Dan").id).isEmpty)
        s.songsScope = .all; s.words = .spotify
        #expect(!s.albumsHaveAll)
    }

    @Test func albumsShowTheLibraryFirstAndReadTheAllListQuietly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) albumsShowTheLibraryFirstAndReadTheAllListQuietly") }

        var s = state(allRead: false)
        #expect(shown(s).count == 3)
        s.top.sel = s.rows(for: s.top).firstIndex(of: .albums) ?? -1
        let fx = send(&s, .select)
        #expect(s.top.screen == .albums && !s.top.loading)
        #expect(fx.contains(.readArtTracks(token: s.artTok, playlist: Playlist.allSongsID)))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .album(Self.queen.id)) ?? -1  // Greatest Hits by Queen, row 1
        #expect(s.top.sel == 1)
        send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.allSongsID, tracks: Self.all))
        #expect(shown(s).count == 5)
        #expect(s.rows(for: s.top)[s.top.sel] == .album(Self.queen.id) && s.top.sel == 3)  // no jump
        // Read once: a second open reads nothing more.
        send(&s, .menu)
        #expect(!send(&s, .select).contains { if case .readArtTracks = $0 { true } else { false } })
    }

    /// Codex on #756: Albums opened while the stored login comes back reads the All list
    /// when the login is back.
    @Test func albumsOpenedDuringTheLoginCheckReadTheAllListAfterIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) albumsOpenedDuringTheLoginCheckReadTheAllListAfterIt") }

        var s = state(allRead: false)
        s.signedIn = false; s.restoring = true; s.authAttempt = 1
        s.top.sel = s.rows(for: s.top).firstIndex(of: .albums) ?? -1
        #expect(!send(&s, .select).contains { if case .readArtTracks = $0 { true } else { false } })
        #expect(s.top.screen == .albums)
        #expect(send(&s, .restored(token: 1, ok: true)).contains(.readArtTracks(token: s.artTok, playlist: Playlist.allSongsID)))
    }

    @Test func coverFlowKeepsItsMiddleAlbumWhenTheAllListComes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowKeepsItsMiddleAlbumWhenTheAllListComes") }

        var s = state(allRead: false)
        s.coverFlowShows = .albumsOnly
        s.top.sel = s.rows(for: s.top).firstIndex(of: .coverFlow) ?? -1
        send(&s, .select)
        #expect(s.top.screen == .coverFlow)
        let middle = s.coverFlowAlbums[s.top.sel].id
        send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.allSongsID, tracks: Self.all))
        #expect(s.coverFlowAlbums.count == 5 && s.coverFlowAlbums[s.top.sel].id == middle)
    }

    @Test func aRereadOfTheAllListKeepsTheSelectedAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRereadOfTheAllListKeepsTheSelectedAlbum") }

        var s = state()
        s.stack.append(Frame(screen: .albums))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .album(Self.queen.id)) ?? -1
        s.refreshing.insert(Playlist.allSongsID)
        let fewer = Self.all.filter { $0.artist != "Steely Dan" }  // Aja left the playlists
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: fewer))
        #expect(shown(s).count == 4 && s.rows(for: s.top)[s.top.sel] == .album(Self.queen.id))
    }

    /// Codex on #756: an opened album that only playlists have keeps its songs when the library
    /// is read again, and changes with the All list.
    @Test func anOpenedOutsideAlbumKeepsItsSongsWhenTheLibraryIsReadAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOpenedOutsideAlbumKeepsItsSongsWhenTheLibraryIsReadAgain") }

        var s = state()
        let aja = Self.own("Aja", "Steely Dan").id
        s.library.append(Playlist(id: aja, name: "", tracks: s.tracks(in: aja)))
        s.loadedTracks.insert(aja)
        s.refreshing.insert(Playlist.libraryID)
        send(&s, .tracksRefreshed(playlist: Playlist.libraryID, tracks: Self.library))
        #expect(s.tracks(in: aja).map(\.id) == ["applemusic:song:aja1", "applemusic:song:aja2"])
        // Step D: its own read (the whole album from the catalog) stays while the album is there,
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: Self.all.filter { $0.id != "applemusic:song:aja2" }))
        #expect(s.tracks(in: aja).map(\.id) == ["applemusic:song:aja1", "applemusic:song:aja2"])
        // and an album that left the playlists has no songs.
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: Self.all.filter { $0.artist != "Steely Dan" }))
        #expect(s.tracks(in: aja).isEmpty && !s.albums.contains { $0.id == aja })
        #expect(!s.loadedTracks.contains(aja) && s.readAt[aja] == nil)  // read again at its next open
        // Codex on #757: when it comes back to the playlists, it opens with its songs again.
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: Self.all))
        #expect(s.tracks(in: aja).map(\.id) == ["applemusic:song:aja1", "applemusic:song:aja2"])
        #expect(s.albums.contains { $0.id == aja })
    }

    /// Codex on #757: an outside album opened with its catalog read (more songs than the playlists
    /// have) leaves the playlists and comes back. Its next open reads again, so the screen rows are
    /// the read's songs, the same list in the same order that the player queues.
    @Test func anOutsideAlbumThatComesBackShowsTheSameSongsAsTheQueue() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOutsideAlbumThatComesBackShowsTheSameSongsAsTheQueue") }

        var s = state()
        let ajaAlbum = Self.own("Aja", "Steely Dan"), aja = ajaAlbum.id
        let catalog = (1...3).map { (n: Int) in Self.song("aja\(n)", "Steely Dan", ajaAlbum, n) }  // aja3: catalog only
        s.library.append(Playlist(id: aja, name: "", tracks: catalog))
        s.loadedTracks.insert(aja); s.readAt[aja] = 100
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: Self.all.filter { $0.artist != "Steely Dan" }))
        #expect(s.tracks(in: aja).isEmpty && !s.isLoaded(.tracks(playlist: aja)))
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: Self.all))
        #expect(!s.isLoaded(.tracks(playlist: aja)))  // the open reads it again
        s.tok += 1
        s.stack.append(Frame(screen: .tracks(playlist: aja), loading: true, token: s.tok))
        send(&s, .tracksLoaded(token: s.tok, playlist: aja, tracks: catalog))
        #expect(s.tracks(in: aja).map(\.id) == catalog.map(\.id))
    }

    /// CTO on #756: the album lists are kept (`AlbumListCache`) and follow every input: a reread
    /// of the All list, the Library setting, the Cover Flow setting, log out, and a state copy.
    @Test func theKeptAlbumListsFollowTheirInputs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theKeptAlbumListsFollowTheirInputs") }

        var s = state()
        let aja = Self.own("Aja", "Steely Dan").id
        #expect(s.albums.count == 5 && s.coverFlowAlbums.count == 5 && s.album(aja) != nil)
        let before = s
        // A reread of the All list without Steely Dan.
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: Self.all.filter { $0.artist != "Steely Dan" }))
        #expect(s.albums.count == 4 && s.coverFlowAlbums.count == 4 && s.album(aja) == nil && s.tracks(in: aja).isEmpty)
        #expect(before.albums.count == 5 && before.tracks(in: aja).count == 2)  // the copy keeps its own lists
        // The Library setting.
        s.songsScope = .libraryOnly
        #expect(s.albums.count == 3 && s.album(aja) == nil && s.tracks(in: aja).isEmpty)
        s.songsScope = .all
        #expect(s.albums.count == 4)
        // The Cover Flow setting: the playlists join and leave.
        s.library.append(Playlist(id: "applemusic:playlist:p.1", name: "Road Trip", tracks: []))
        #expect(s.coverFlowAlbums.count == 5)
        s.coverFlowShows = .albumsOnly
        #expect(s.coverFlowAlbums.count == 4)
        // Log out empties the library (`signOut`).
        s.library = []
        #expect(s.albums.isEmpty && s.coverFlowAlbums.isEmpty && s.outsideTracks.isEmpty && s.tracks(in: Self.blue.id).isEmpty)
    }

    /// Codex on #756: a playlist change makes the All list old; Albums reads it again on open.
    @Test func albumsReadAnOldAllListAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) albumsReadAnOldAllListAgain") }

        var s = state()
        s.readAt[Playlist.allSongsID] = -.infinity
        s.top.sel = s.rows(for: s.top).firstIndex(of: .albums) ?? -1
        #expect(send(&s, .select).contains(.refreshTracks(playlist: Playlist.allSongsID)))
        var fresh = state()
        fresh.top.sel = fresh.rows(for: fresh.top).firstIndex(of: .albums) ?? -1
        #expect(!send(&fresh, .select).contains(.refreshTracks(playlist: Playlist.allSongsID)))
    }
}
