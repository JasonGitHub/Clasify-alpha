import Testing
@testable import ClasifyCore

/// CLA-257: a tap on Now Playing's cover opens the playing song's album in Cover Flow's song
/// panel, and the cover flies back into it (card AH).
@Suite struct CoverTapTests {
    static let clouds = "spotify:album:5"

    /// Ten albums in Cover Flow; Clouds (index 5) has the songs t5, c2 and c3. Now Playing plays
    /// c3 from Liked Songs, opened from the Liked Songs list. `panelRead`: Clouds' panel was read.
    func nowPlayingC3(panelRead: Bool = true) -> AppState {
        var s = withCoverFlow(tenAlbums)
        s.words.coverOpensAlbum = true
        let album = Album(id: Self.clouds, name: "Clouds")
        s.library[0].tracks += [
            Track(id: "c2", title: "c2", artist: "a", duration: 100, album: album),
            Track(id: "c3", title: "c3", artist: "a", duration: 100, album: album),
        ]
        if panelRead {
            s.library.append(Playlist(id: Self.clouds, name: "", tracks: s.tracks(in: Self.clouds)))
            s.loadedTracks.insert(Self.clouds)
            s.readAt[Self.clouds] = 150
        }
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "c3")
        s.isPlaying = true
        s.stack = [Frame(screen: .main), Frame(screen: .tracks(playlist: Playlist.likedSongsID)), Frame(screen: .now)]
        return s
    }

    func screens(_ s: AppState) -> [Screen] { s.stack.map(\.screen) }

    @Test func theTapPutsCoverFlowAndThePanelUnderNowPlayingWithNoMove() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTapPutsCoverFlowAndThePanelUnderNowPlayingWithNoMove") }

        var s = nowPlayingC3()
        #expect(s.coverTapAlbum?.id == Self.clouds && s.coverTapAlbum?.index == 5)  // the cover takes the tap
        let nav = (s.navSeq, s.wholeSeq, s.navMove)
        let fx = send(&s, .nowCoverTap, now: 151)
        #expect(fx == [] && s.coverTapToken == 1)  // read 1 s ago: no read again; the fly waits for the view
        #expect(screens(s) == [.main, .coverFlow, .albumPanel(album: Self.clouds), .now])
        #expect(s.stack[1].sel == 5 && s.coverFlowAlbum == Self.clouds)  // Clouds in the middle
        #expect(s.stack[2].sel == 2)  // c3, the third song of Clouds
        #expect((s.navSeq, s.wholeSeq, s.navMove) == nav)  // Now Playing stays: no slide
        #expect(s.nowOverPanel && s.current?.track == "c3" && s.isPlaying)
    }

    @Test func theFlyIsMenuSoTheCoverFliesBackAndMenuGoesOnAsFromCoverFlow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFlyIsMenuSoTheCoverFliesBackAndMenuGoesOnAsFromCoverFlow") }

        var s = nowPlayingC3()
        send(&s, .nowCoverTap, now: 151)
        send(&s, .nowCoverFly(token: 1), now: 151)
        #expect(s.top.screen == .albumPanel(album: Self.clouds) && s.navMove == .fly && !s.navForward)
        send(&s, .menu, now: 152)
        #expect(s.top.screen == .coverFlow && s.navMove == .flip)
        send(&s, .menu, now: 153)
        #expect(s.top.screen == .main && s.navMove == .doors)
    }

    @Test func aFlyAfterAnyChangeDoesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFlyAfterAnyChangeDoesNothing") }

        // MENU pressed before the fly: the fly does not take a second step back.
        var s = nowPlayingC3()
        send(&s, .nowCoverTap, .menu, now: 151)
        let after = s
        send(&s, .nowCoverFly(token: 1), now: 151)
        #expect(s == after.droppingTap())
        // Another song came: Now Playing stays.
        s = nowPlayingC3()
        send(&s, .nowCoverTap, now: 151)
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t0")
        send(&s, .nowCoverFly(token: 1), now: 151)
        #expect(s.top.screen == .now && s.coverTap == nil)
        // A wrong token, or a second fly for the same tap: nothing.
        s = nowPlayingC3()
        send(&s, .nowCoverTap, now: 151)
        send(&s, .nowCoverFly(token: 7), now: 151)
        #expect(s.top.screen == .now)
        send(&s, .nowCoverFly(token: 1), .nowCoverFly(token: 1), now: 151)
        #expect(s.top.screen == .albumPanel(album: Self.clouds))
        // After a logout the stack is another one.
        s = nowPlayingC3()
        send(&s, .nowCoverTap, now: 151)
        s.stack = [Frame(screen: .login)]
        send(&s, .nowCoverFly(token: 1), now: 151)
        #expect(screens(s) == [.login])
    }

    @Test func anOldTokenFromALaterCoverFlowViewDoesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOldTokenFromALaterCoverFlowViewDoesNothing") }

        // The view never sent the fly: MENU came first, then a song of the panel was picked.
        // A tap whose stack changed goes in the same step, so a later flight shows its cover.
        var s = nowPlayingC3()
        send(&s, .nowCoverTap, now: 151)
        #expect(s.coverTapToken == 1)
        send(&s, .menu, now: 151)
        #expect(s.coverTapToken == nil)  // the stack changed: the tap goes at once
        send(&s, .select, now: 152)  // c3 again, now from the panel: Now Playing over the panel
        #expect(s.top.screen == .now && s.nowOverPanel && s.coverTapToken == nil)  // so the flight shows its cover
        let before = s
        // A new Cover Flow view sends the old token on its first change.
        send(&s, .nowCoverFly(token: 1), now: 153)
        #expect(s.top.screen == .now && s.stack == before.stack && s.coverTapToken == nil)
    }

    @Test func anAlbumThatCoverFlowDoesNotShowChangesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumThatCoverFlowDoesNotShowChangesNothing") }

        // The service has no cover tap (Spotify, On This Mac).
        var s = nowPlayingC3()
        s.words.coverOpensAlbum = false
        var before = s
        #expect(s.coverTapAlbum == nil)  // the cover takes no tap
        #expect(send(&s, .nowCoverTap, now: 151) == [] && s == before.touchedOnly())
        // A song with no album.
        s = nowPlayingC3()
        s.library[0].tracks[s.library[0].tracks.count - 1].album = nil
        s.library.removeAll { $0.id == Self.clouds }
        before = s
        #expect(s.coverTapAlbum == nil)  // the cover takes no tap
        #expect(send(&s, .nowCoverTap, now: 151) == [] && s == before.touchedOnly())
        // Not on Now Playing.
        s = nowPlayingC3()
        s.stack.removeLast()
        before = s
        #expect(s.coverTapAlbum == nil)  // the cover takes no tap
        #expect(send(&s, .nowCoverTap, now: 151) == [] && s == before.touchedOnly())
    }

    @Test func aPanelNotReadYetLoadsAsFromCoverFlowAndSelectsTheSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPanelNotReadYetLoadsAsFromCoverFlowAndSelectsTheSong") }

        // The read comes after the fly, with the panel on top.
        var s = nowPlayingC3(panelRead: false)
        let fx = send(&s, .nowCoverTap, now: 151)
        let token = s.stack[2].token
        #expect(fx == [.fetchTracks(token: token, playlist: Self.clouds)] && s.coverTapToken == 1)
        #expect(s.stack[2].loading && s.nowOverPanel)
        send(&s, .nowCoverFly(token: 1), now: 151)
        #expect(s.top.screen == .albumPanel(album: Self.clouds) && s.top.loading)
        let songs = s.library[0].tracks.filter { $0.album?.id == Self.clouds }
        send(&s, .tracksLoaded(token: token, playlist: Self.clouds, tracks: songs), now: 152)
        #expect(!s.top.loading && s.top.sel == 2 && s.panelSong == nil)
        // The read comes while Now Playing is still over the panel.
        s = nowPlayingC3(panelRead: false)
        send(&s, .nowCoverTap, now: 151)
        send(&s, .tracksLoaded(token: s.stack[2].token, playlist: Self.clouds, tracks: songs), now: 151)
        #expect(s.top.screen == .now && !s.stack[2].loading && s.stack[2].sel == 2)
        send(&s, .nowCoverFly(token: 1), now: 151)
        #expect(s.top.screen == .albumPanel(album: Self.clouds) && s.navMove == .fly)
    }

    @Test func offlineTheTapOpensThePanelAtOnceWithASlideBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offlineTheTapOpensThePanelAtOnceWithASlideBack") }

        // No cover flies offline, so no Cover Flow view comes to send the fly.
        var s = nowPlayingC3()
        s.offline = true
        let nav = s.navSeq
        send(&s, .nowCoverTap, now: 151)
        #expect(screens(s) == [.main, .coverFlow, .albumPanel(album: Self.clouds)] && s.stack[2].sel == 2)
        #expect(s.navSeq == nav + 1 && s.navMove == .push && !s.navForward && s.coverTapToken == nil)
    }

    @Test func aSongFromAPlaylistFindsItsLibraryAlbumByNameAndArtist() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongFromAPlaylistFindsItsLibraryAlbumByNameAndArtist") }

        // Apple Music gives a playlist's song an album ID made from the album's name and artist,
        // not the library album's ID (CLA-250's join rule).
        var s = nowPlayingC3()
        let copy = Track(id: "p1", title: "c3", artist: "a", duration: 100, album: Album(id: "made:clouds", name: "clouds"))
        s.library.append(Playlist(id: "spotify:playlist:p", name: "Mix", tracks: [copy]))
        s.loadedTracks.insert("spotify:playlist:p")
        s.current = TrackRef(playlist: "spotify:playlist:p", track: "p1")
        #expect(s.coverTapAlbum?.id == Self.clouds && s.coverTapAlbum?.index == 5)
        send(&s, .nowCoverTap, now: 151)
        #expect(screens(s) == [.main, .coverFlow, .albumPanel(album: Self.clouds), .now])
        #expect(s.stack[2].sel == 2 && s.nowOverPanel)  // c3 by its title and artist; the cover flies back
        // Another artist's album with the same name is not that album.
        s = nowPlayingC3()
        let other = Track(id: "p2", title: "x", artist: "b", duration: 100, album: Album(id: "made:clouds:b", name: "Clouds"))
        s.library.append(Playlist(id: "spotify:playlist:p", name: "Mix", tracks: [other]))
        s.current = TrackRef(playlist: "spotify:playlist:p", track: "p2")
        #expect(s.coverTapAlbum == nil)
    }

    @Test func nowOverPanelAlsoHoldsForASongOfThePanelsAlbumFromAnotherList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nowOverPanelAlsoHoldsForASongOfThePanelsAlbumFromAnotherList") }

        // New: the panel's album, played from Liked Songs.
        var s = nowPlayingC3()
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow), Frame(screen: .albumPanel(album: Self.clouds)), Frame(screen: .now)]
        #expect(s.nowOverPanel)
        // As before: another album's song does not fly back, and Now Playing opened from a list
        // (not the panel) goes back with a slide.
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t0")
        #expect(!s.nowOverPanel)
        s = nowPlayingC3()
        #expect(!s.nowOverPanel)
        send(&s, .menu, now: 151)
        #expect(s.top.screen == .tracks(playlist: Playlist.likedSongsID) && s.navMove == .push)
    }
}

extension AppState {
    /// The state as `.nowCoverFly` leaves it when it drops: no tap waits.
    fileprivate func droppingTap() -> AppState { var s = self; s.coverTap = nil; return s }
    /// The state after an input that changed nothing but `touched`.
    /// The tap was input too (the idle time to Now Playing), at 151 in these tests.
    fileprivate func touchedOnly() -> AppState { var s = self; s.touched = true; s.lastInputAt = 151; return s }
}
