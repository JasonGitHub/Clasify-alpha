import Testing
@testable import ClasifyCore

/// CLA-348 (Jason 22:32 JST 12-15): the restored song shows "N of M" again. After the one-song
/// read (CLA-338) its list reads quietly in the background, last in line, never while a song
/// loads, and the count fills in with no other change on screen.
@Suite struct ResumeListTests {
    let spot = ResumeSpot(service: .spotify, list: "focus", track: "f2", t: 20)

    /// The restored song on screen, paused, its list a known row that is not read yet, and no
    /// other read of the library running.
    func restored(list: String = "focus", tracks: [Track] = [focus.tracks[2]], track: String = "f2") -> AppState {
        var s = mainMenu()
        s.library.removeAll { $0.id == "focus" }
        s.library.append(focusInfo)
        s.loadedTracks.remove("focus")
        s.resumeWaiting = ResumeSpot(service: .spotify, list: list, track: track, t: 20)
        send(&s, .tick, .resumeRead(list: list, track: track, tracks: tracks))
        return s
    }

    func quiet(_ s: inout AppState) {
        s.artReads = [:]; s.refreshing = []
    }

    func listRead(_ fx: [Effect], _ id: String) -> Int? {
        for e in fx { if case .readArtTracks(let token, let list) = e, list == id { return token } }
        return nil
    }

    @Test func theListReadsInTheBackgroundAndTheCountFillsIn() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theListReadsInTheBackgroundAndTheCountFillsIn") }

        var s = restored()
        #expect(s.current == TrackRef(playlist: "focus", track: "f2") && s.resumePick != nil)
        #expect(s.tracks(in: "focus").isEmpty)  // no count yet
        quiet(&s)
        let token = try #require(listRead(send(&s, .tick), "focus"))
        let (t, pick, spot, playing) = (s.t, s.resumePick, s.resumeSpot, s.isPlaying)
        send(&s, .artTracksRead(token: token, playlist: "focus", tracks: focus.tracks))
        #expect(s.tracks(in: "focus").firstIndex { $0.id == "f2" } == 2 && s.tracks(in: "focus").count == 8)
        // Nothing else changes: the place, the pick, paused, the saved spot (so no spot write).
        #expect(s.t == t && s.resumePick == pick && s.resumeSpot == spot && s.isPlaying == playing)
        #expect(listRead(send(&s, .tick), "focus") == nil)  // read once
    }

    /// Last in line: not while another read of the library runs, a list opens, or a song loads.
    @Test func theReadWaitsForOtherReadsAndForALoad() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theReadWaitsForOtherReadsAndForALoad") }

        var s = restored()
        quiet(&s)
        s.artReads["liked"] = 99
        #expect(listRead(send(&s, .tick), "focus") == nil)
        s.artReads = [:]; s.refreshing = [AppState.readKey(.playlists)]
        #expect(listRead(send(&s, .tick), "focus") == nil)
        s.refreshing = []; s.loadPending = true
        #expect(listRead(send(&s, .tick), "focus") == nil)
        s.loadPending = false
        #expect(listRead(send(&s, .tick), "focus") != nil)
    }

    /// A failed read keeps nothing and is tried again when the network or the app comes back;
    /// an empty answer keeps nothing and is not tried again.
    @Test func aFailedReadIsTriedAgainAnEmptyAnswerIsNot() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedReadIsTriedAgainAnEmptyAnswerIsNot") }

        var s = restored()
        quiet(&s)
        let first = try #require(listRead(send(&s, .tick), "focus"))
        send(&s, .artTracksRead(token: first, playlist: "focus", tracks: nil))
        #expect(!s.loadedTracks.contains("focus") && listRead(send(&s, .tick), "focus") == nil)
        send(&s, .activated); quiet(&s)  // the app back in front (it may reread what shows)
        let again = try #require(listRead(send(&s, .tick), "focus"))
        send(&s, .artTracksRead(token: again, playlist: "focus", tracks: []))
        #expect(!s.loadedTracks.contains("focus") && s.tracks(in: "focus").isEmpty)
        send(&s, .activated); quiet(&s)
        #expect(listRead(send(&s, .tick), "focus") == nil)
    }

    /// A playlist that is not in the read playlist list is not read (no row with no name).
    @Test func aListThatIsNoKnownRowIsNotRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aListThatIsNoKnownRowIsNotRead") }

        var s = restored()
        s.library.removeAll { $0.id == "focus" }
        s.playlistsLoaded = true
        quiet(&s)
        let fx = send(&s, .tick)
        #expect(listRead(fx, "focus") == nil && !fx.contains(.refreshPlaylists))
    }

    /// Codex on #921: after a Mac restart the playlist list is not read yet (no read-ahead), so
    /// the restored playlist is no known row. The playlist list reads quietly first, once, then
    /// the list.
    @Test func onTheMacThePlaylistListReadsFirst() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onTheMacThePlaylistListReadsFirst") }

        var s = restored()
        s.library.removeAll { $0.id == "focus" }
        #expect(!s.playlistsLoaded && !s.features.readAhead)
        quiet(&s)
        let fx = send(&s, .tick)
        #expect(fx.contains(.refreshPlaylists) && listRead(fx, "focus") == nil)
        #expect(!send(&s, .tick).contains(.refreshPlaylists))  // once
        let token = try #require(listRead(send(&s, .playlistsRefreshed([focusInfo])), "focus"))
        send(&s, .artTracksRead(token: token, playlist: "focus", tracks: focus.tracks))
        #expect(s.tracks(in: "focus").count == 8)
    }

    /// An album's list is kept as an opened album panel keeps it: hidden, and once after the
    /// playlist list comes again.
    @Test func anAlbumListIsKeptHiddenAndOnce() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumListIsKeptHiddenAndOnce") }

        let album = "spotify:album:a1"
        let songs = (0..<3).map { Track(id: "a\($0)", title: "a\($0)", artist: "x", duration: 30, album: Album(id: album, name: "A")) }
        var s = restored(list: album, tracks: [songs[1]], track: "a1")
        #expect(s.current == TrackRef(playlist: album, track: "a1"))
        quiet(&s)
        let token = try #require(listRead(send(&s, .tick), album))
        send(&s, .artTracksRead(token: token, playlist: album, tracks: songs))
        #expect(s.tracks(in: album).firstIndex { $0.id == "a1" } == 1 && Playlist.isHidden(album))
        s.refreshing.insert(AppState.readKey(.playlists))
        send(&s, .playlistsRefreshed([focusInfo]))
        #expect(s.library.filter { $0.id == album }.count == 1)
    }

    /// The shown song keeps its words and cover when the list lands: the kept copy wins.
    @Test func theShownSongKeepsItsCopy() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theShownSongKeepsItsCopy") }

        var shown = focus.tracks[2]
        shown.title = "kept words"; shown.coverID = "kept-cover"
        var s = restored(tracks: [shown])
        quiet(&s)
        let token = try #require(listRead(send(&s, .tick), "focus"))
        send(&s, .artTracksRead(token: token, playlist: "focus", tracks: focus.tracks))
        let row = try #require(s.tracks(in: "focus").first { $0.id == "f2" })
        #expect(row.title == "kept words" && row.coverID == "kept-cover")
        #expect(s.tracks(in: "focus").count == 8)
    }

    /// The list lands after Play started the restored song: no rollback, the count shows.
    @Test func theListLandsWhileTheSongLoads() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theListLandsWhileTheSongLoads") }

        var s = restored()
        quiet(&s)
        let token = try #require(listRead(send(&s, .tick), "focus"))
        send(&s, .transport(.playPause))
        #expect(s.loadPending && s.isPlaying)
        let current = s.current
        send(&s, .artTracksRead(token: token, playlist: "focus", tracks: focus.tracks))
        #expect(s.current == current && s.isPlaying && s.loadPending)
        #expect(s.tracks(in: "focus").firstIndex { $0.id == "f2" } == 2)
    }

    /// On the phone it waits for the albums list, the All list and the playlist list (so the row
    /// is known), then goes before the read-ahead's later keys (here the artists).
    @Test func onThePhoneItGoesAfterTheMainListsBeforeTheRest() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onThePhoneItGoesAfterTheMainListsBeforeTheRest") }

        let p = ReadAheadTests.playlist, songs = ReadAheadTests.songs
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        s.coverFlowShows = .albumsOnly  // the read-ahead's own order (CLA-247)
        s.resumeWaiting = ResumeSpot(service: .appleMusic, list: p.id, track: songs[1].id, t: 5)
        send(&s, .tick)
        let albums = try #require(s.artReads[Playlist.libraryID]), all = try #require(s.artReads[Playlist.allSongsID])
        send(&s, .resumeRead(list: p.id, track: songs[1].id, tracks: [songs[1]]))
        #expect(s.current == TrackRef(playlist: p.id, track: songs[1].id))
        send(&s, .artTracksRead(token: albums, playlist: Playlist.libraryID, tracks: songs))
        let fx = send(&s, .artTracksRead(token: all, playlist: Playlist.allSongsID, tracks: songs))
        #expect(fx.contains(.refreshPlaylists) && listRead(fx, p.id) == nil)  // its row is not known yet
        let after = send(&s, .playlistsRefreshed([p]))
        let token = try #require(listRead(after, p.id))
        #expect(!after.contains(.refreshArtists))  // the rest waits
        let rest = send(&s, .artTracksRead(token: token, playlist: p.id, tracks: songs))
        #expect(s.tracks(in: p.id).count == 3 && rest.contains(.refreshArtists))
    }
}
