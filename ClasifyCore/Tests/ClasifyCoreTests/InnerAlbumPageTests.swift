import Testing
@testable import ClasifyCore

/// #1170: the Duo inner display's open album, song page and bar, the fold after a pick (F3),
/// and the keys that screen does not have.
@Suite struct InnerAlbumPageTests {
    /// Wide, with album 0 open.
    func openAlbum(now: Double = 100) -> AppState {
        var s = InnerAlbumsTests.wide()
        send(&s, .flowTap(index: 0), now: now)
        #expect(s.inner.open && s.inner.move?.target == 1)
        return s
    }

    func screens(_ s: AppState) -> [Screen] { s.stack.map(\.screen) }

    @Test func aTapOnTheCoverOrBesideItClosesTheAlbumAndATapOnTheMiddleOpensItAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTapOnTheCoverOrBesideItClosesTheAlbumAndATapOnTheMiddleOpensItAgain") }

        var s = openAlbum()
        #expect(abs(s.innerFold(at: 100) - 0) < 1e-9 && abs(s.innerFold(at: 102) - 1) < 1e-3)
        send(&s, .albumClose, now: 102)
        #expect(!s.inner.open && s.inner.move?.target == 0)
        let halfway = s.innerFold(at: 102.15)
        #expect(halfway > 0.2 && halfway < 0.8)
        send(&s, .flowTap(index: 0), now: 102.15)  // the cover, while it closes: open again
        #expect(s.inner.open && abs(s.innerFold(at: 102.15) - halfway) < 1e-9)
        #expect(s.stack == [Frame(screen: .main)])
    }

    /// #1260: a drag on the strip just after a close ends the close's spring, so the screen
    /// draws the strip's own middle cover, not the sleeve, under the finger.
    @Test func aDragOnTheStripJustAfterACloseEndsTheClose() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDragOnTheStripJustAfterACloseEndsTheClose") }

        var s = openAlbum()
        send(&s, .albumClose, now: 102)
        #expect(!s.inner.open && s.inner.move?.target == 0 && s.innerFold(at: 102.5) > 0.0005)
        send(&s, .flowDrag(travel: -0.1), now: 102.5)
        #expect(s.inner.move == nil && s.innerFold(at: 102.5) == 0)
        #expect(s.inner.drag != nil && abs(s.innerPlace(at: 102.5) - 0.1) < 1e-9)
    }

    @Test func aTapOnASideCoverJustAfterACloseEndsTheCloseAndAMiddleTapReopens() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTapOnASideCoverJustAfterACloseEndsTheCloseAndAMiddleTapReopens") }

        var s = openAlbum()
        send(&s, .albumClose, now: 102)
        send(&s, .flowTap(index: 1), now: 102.3)  // a side cover: the strip glides, the close ends
        #expect(s.inner.move == nil && s.innerFold(at: 102.3) == 0 && s.inner.glide?.target == 1 && !s.inner.open)
        var t = openAlbum()
        send(&t, .albumClose, now: 102)
        send(&t, .flowTap(index: 0), now: 102.3)  // the middle one opens again from where its close is
        #expect(t.inner.open && t.inner.move?.target == 1 && t.innerFold(at: 102.3) > 0.0005)
    }

    @Test func thePageFollowsTheFingerAndALiftClosesOrGoesBackOpen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePageFollowsTheFingerAndALiftClosesOrGoesBackOpen") }

        var s = openAlbum()
        send(&s, .pageDrag(progress: 0.7), now: 103)
        #expect(s.inner.page == 0.7 && s.innerFold(at: 103) == 0.7 && s.inner.move == nil)
        send(&s, .pageDrag(progress: -0.5), now: 103.1)
        #expect(s.inner.page == 0)  // never past closed
        send(&s, .pageDrag(progress: 0.7), now: 103.2)
        send(&s, .pageLift(velocity: 0), now: 103.2)  // 0.7 stays over 0.62: back open
        #expect(s.inner.open && s.inner.page == nil && s.inner.move?.target == 1)
        send(&s, .pageDrag(progress: 0.7), now: 104)
        send(&s, .pageLift(velocity: -1), now: 104)  // 0.7 - 0.18 = 0.52: closes
        #expect(!s.inner.open && s.inner.move?.target == 0)
        send(&s, .pageDrag(progress: 0.5), now: 105)  // a closed album has no page
        send(&s, .pageLift(velocity: 0), now: 105)
        #expect(s.inner.page == nil && !s.inner.open)
    }

    @Test func aSongTapPlaysWithNoNowPlayingAndThePageStaysOpen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongTapPlaysWithNoNowPlayingAndThePageStaysOpen") }

        var s = openAlbum()
        let id = s.coverFlowAlbums[0].id
        send(&s, .songTap(row: 0), now: 103)
        #expect(s.current?.playlist == id && s.isPlaying && s.inner.open && s.inner.picked)
        #expect(screens(s) == [.main])
        #expect(s.innerBar == s.current)
        send(&s, .songTap(row: 5), now: 104)  // no such row: nothing
        #expect(s.current?.playlist == id)
    }

    @Test func aPickOnTheInnerEndsAFrontCoverFlowStartThatWaitsForItsRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPickOnTheInnerEndsAFrontCoverFlowStartThatWaitsForItsRead") }

        // Codex on #1179: Play on an unread album of the front's Cover Flow, then an unfold and a
        // pick here: the late read must not start that album and push Now Playing.
        var s = openAlbum()
        s.startOnCovers = true; s.startToken = 77; s.startList = "applemusic:album:9"
        send(&s, .songTap(row: 0), now: 103)
        #expect(!s.startOnCovers && s.startToken == nil)
        // The same for a list start or a shuffle that waits on an outer list's read.
        var list = openAlbum()
        list.stack.append(Frame(screen: .tracks(playlist: "applemusic:playlist:x"), loading: true, token: 78))
        list.startToken = 78; list.shuffleToken = 78
        send(&list, .songTap(row: 0), now: 103)
        #expect(list.startToken == nil && list.shuffleToken == nil && list.current != nil)
        var bar = InnerAlbumsTests.wide()
        bar.startOnCovers = true; bar.startToken = 77
        send(&bar, .barPlay, now: 100)
        #expect(!bar.startOnCovers && bar.startToken == nil && bar.current != nil)
    }

    @Test func aClosedAlbumTakesNoSongTap() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aClosedAlbumTakesNoSongTap") }

        var s = InnerAlbumsTests.wide()
        send(&s, .songTap(row: 0), now: 100)
        #expect(s.current == nil && !s.inner.picked)
    }

    @Test func nothingPlayedTheBarShowsTheMiddleAlbumsFirstSongAndPlayStartsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nothingPlayedTheBarShowsTheMiddleAlbumsFirstSongAndPlayStartsIt") }

        var s = InnerAlbumsTests.wide()
        let id = s.coverFlowAlbums[0].id
        let first = s.tracks(in: id)[0].id
        #expect(s.innerBar == TrackRef(playlist: id, track: first))
        send(&s, .barPlay, now: 100)
        #expect(s.current == TrackRef(playlist: id, track: first) && s.isPlaying)
        #expect(screens(s) == [.main] && !s.inner.open)
        // With a song, the bar's Play is the lock card's key; `.barPlay` changes nothing.
        let (current, stack) = (s.current, s.stack)
        send(&s, .barPlay, now: 101)
        #expect(s.current == current && s.stack == stack && s.isPlaying)
        send(&s, .transport(.playPause), now: 110)  // after the start's hold (CLA-353, 8 s)
        #expect(!s.isPlaying && screens(s) == [.main])
    }

    @Test func afterARestartTheBarShowsTheLastSongPausedAndNotWhileLoadingOrEmpty() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterARestartTheBarShowsTheLastSongPausedAndNotWhileLoadingOrEmpty") }

        var s = InnerAlbumsTests.wide()
        let last = TrackRef(playlist: Playlist.libraryID, track: "t3")
        s.current = last; s.isPlaying = false
        #expect(s.innerBar == last)
        s.loadedTracks = []
        #expect(s.innerLook == .loading && s.innerBar == last)
        s.current = nil
        #expect(s.innerBar == nil)  // loading with no last song: no bar
        let empty = InnerAlbumsTests.wide([])
        #expect(empty.innerBar == nil)
    }

    @Test func aTapOnTheBarsSongGoesToItsAlbumAndOpensItInTheMiddle() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTapOnTheBarsSongGoesToItsAlbumAndOpensItInTheMiddle") }

        var s = InnerAlbumsTests.wide()
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t2")
        let album = "applemusic:album:2"
        send(&s, .barSongTap, now: 100)
        #expect(s.inner.middle == album && s.inner.glide?.target == Double(s.innerIndex) && !s.inner.open)
        send(&s, .barSongTap, now: 101)  // in the middle now: it opens
        #expect(s.inner.open && s.inner.glide == nil)
        // Nothing played: the bar's song is the middle album's, so it opens.
        var fresh = InnerAlbumsTests.wide()
        send(&fresh, .barSongTap, now: 100)
        #expect(fresh.inner.open && fresh.innerIndex == 0)
    }

    @Test func aFoldAfterAPickShowsNowPlayingOverTheOuterScreenAndMenuGoesBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFoldAfterAPickShowsNowPlayingOverTheOuterScreenAndMenuGoesBack") }

        var s = InnerAlbumsTests.apple()
        s.stack.append(Frame(screen: .settings))  // the outer display's screen
        send(&s, .screenShape(.wide), now: 99)
        send(&s, .flowTap(index: 0), now: 100)
        send(&s, .songTap(row: 0), now: 101)
        #expect(screens(s) == [.main, .settings])
        send(&s, .screenShape(.short), now: 102)
        #expect(screens(s) == [.main, .settings, .now] && !s.inner.picked && s.inner.keepMiddle)
        send(&s, .menu, now: 103)
        #expect(screens(s) == [.main, .settings])
        // Pick, fold, unfold: the inner screen again, the album in the middle, closed (F4).
        send(&s, .screenShape(.wide), now: 104)
        #expect(s.innerIndex == 0 && !s.inner.open && screens(s) == [.main, .settings])
    }

    @Test func aFoldAfterAPickOverAListThatStillLoadsDropsThatList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFoldAfterAPickOverAListThatStillLoadsDropsThatList") }

        var s = InnerAlbumsTests.apple()
        s.stack.append(Frame(screen: .playlists))
        s.stack.append(Frame(screen: .tracks(playlist: "applemusic:playlist:x"), loading: true, token: 90))
        send(&s, .screenShape(.wide), now: 99)
        send(&s, .flowTap(index: 0), now: 100)
        send(&s, .songTap(row: 0), now: 101)
        send(&s, .screenShape(.short), now: 102)
        #expect(screens(s) == [.main, .playlists, .now])
        send(&s, .menu, now: 103)
        #expect(screens(s) == [.main, .playlists] && !s.top.loading)
    }

    @Test func aFoldWithNoPickKeepsTheOuterScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFoldWithNoPickKeepsTheOuterScreen") }

        var s = InnerAlbumsTests.apple()
        s.stack.append(Frame(screen: .settings))
        send(&s, .screenShape(.wide), now: 99)
        send(&s, .flowTap(index: 0), now: 100)
        send(&s, .screenShape(.short), now: 101)
        #expect(screens(s) == [.main, .settings])
    }

    @Test func aFoldDuringAPageSwipeStopsAtTheNearerEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFoldDuringAPageSwipeStopsAtTheNearerEnd") }

        var s = openAlbum()
        send(&s, .pageDrag(progress: 0.3), now: 103)
        send(&s, .screenShape(.short), now: 103)
        #expect(!s.inner.keepMiddle && s.inner.page == nil && s.inner.move == nil)  // closed
        var t = openAlbum()
        send(&t, .pageDrag(progress: 0.8), now: 103)
        send(&t, .screenShape(.short), now: 103)
        #expect(t.inner.keepMiddle && t.inner.page == nil)  // open: F4 at the unfold
    }

    @Test func theWheelsKeysDoNothingWhileTheInnerShowsAndTheLockCardsKeysAct() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWheelsKeysDoNothingWhileTheInnerShowsAndTheLockCardsKeysAct") }

        var s = InnerAlbumsTests.apple()
        s.stack.append(Frame(screen: .settings))
        send(&s, .screenShape(.wide))
        let before = s
        let keys: [Action] = [.wheel(1), .select, .menu, .play, .next, .prev, .holdHome, .holdCenter, .nowCoverTap,
                              .wheelFollow(turned: 1), .wheelFollowEnd, .searchType("a"), .searchDelete]
        for key in keys {
            #expect(send(&s, key).isEmpty, "\(key)")
            #expect(s == before, "\(key)")
        }
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t1"); s.isPlaying = true
        send(&s, .transport(.playPause))
        #expect(!s.isPlaying && screens(s) == [.main, .settings])
        send(&s, .toggleShuffle)
        #expect(s.shuffle != before.shuffle)
        // Off the inner display the same keys act as before.
        send(&s, .screenShape(.tall))
        send(&s, .menu)
        #expect(screens(s) == [.main])
    }

    @Test func aResetOrALogOutClearsTheInnerScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aResetOrALogOutClearsTheInnerScreen") }

        var s = InnerAlbumsTests.wide()
        send(&s, .flowTap(index: 3), now: 100)
        send(&s, .flowTap(index: 3), now: 110)
        s.inner.load = InnerLoad(token: 4, failed: true)
        #expect(s.inner.open)
        var reset = s
        send(&reset, .reset)
        // #1287: both leave a set-up phone signed out on the login screen, which shows the welcome
        // (on the phone that is the never-asked state: the phone app sends neither action).
        #expect(reset.inner == InnerAlbums() && reset.phoneScreen == .wide && reset.innerLook == .welcome)
        var out = s
        send(&out, .expire)  // the session ends: signed out, the login screen
        #expect(out.inner == InnerAlbums() && out.innerLook == .welcome)
    }

    @Test func theInnerStripFollowsTheCoverFlowSettingAsTheFrontDoes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theInnerStripFollowsTheCoverFlowSettingAsTheFrontDoes") }

        // Apple Music's Cover Flow setting is All (playlists with the albums) or Albums Only.
        var s = InnerAlbumsTests.wide()
        s.library.append(Playlist(id: "applemusic:playlist:p", name: "Road Trip", tracks: [s.library[0].tracks[0]]))
        s.playlistsLoaded = true
        s.coverFlowShows = .all
        #expect(s.coverFlowAlbums.contains { $0.id == "applemusic:playlist:p" } == s.words.coverFlowPlaylists)
        s.coverFlowShows = .albumsOnly
        #expect(!s.coverFlowAlbums.contains { $0.id == "applemusic:playlist:p" } && s.coverFlowAlbums.count == 10)
        #expect(s.innerLook == .albums)
    }
}
