import Testing
@testable import ClasifyCore

/// #1170 (Codex on set #1182): an entry of the inner strip whose songs were never read (a
/// playlist with Cover Flow's All setting, or an album) reads them when it opens or when the
/// bar's Play starts it, as the front's song panel and Cover Flow start do.
@Suite struct InnerSongReadTests {
    static let mix = "p.mix"
    static let songs = [Track(id: "m0", title: "m0", artist: "a", duration: 100, missing: true),
                        Track(id: "m1", title: "m1", artist: "a", duration: 100)]

    /// Wide, with an unread playlist on the strip, in the middle (at rest at 103).
    func mixInTheMiddle() -> AppState {
        var s = InnerAlbumsTests.apple()
        s.library.append(Playlist(id: Self.mix, name: "Road Mix", tracks: []))
        s.coverFlowShows = .all  // after the library change: it renews the albums list
        send(&s, .screenShape(.wide), now: 100)
        let i = s.coverFlowAlbums.firstIndex { $0.id == Self.mix } ?? -1
        #expect(i >= 0)
        send(&s, .flowTap(index: i), now: 100)
        #expect(s.innerAlbum?.id == Self.mix && s.inner.songs == nil)
        return s
    }
    func tap(_ s: AppState) -> Action { .flowTap(index: s.coverFlowAlbums.firstIndex { $0.id == Self.mix } ?? -1) }

    @Test func openingAnUnreadPlaylistReadsItsSongsOnceAndThePageWaitsForThem() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) openingAnUnreadPlaylistReadsItsSongsOnceAndThePageWaitsForThem") }

        var s = mixInTheMiddle()
        let fx = send(&s, tap(s), now: 103)
        let token = s.inner.songs?.token ?? -1
        #expect(s.inner.open && s.innerPage == .loading)
        #expect(fx.contains(.fetchTracks(token: token, playlist: Self.mix)))
        send(&s, .albumClose, now: 104)
        #expect(!send(&s, tap(s), now: 105).contains { if case .fetchTracks = $0 { true } else { false } })
        send(&s, .tracksLoaded(token: token, playlist: Self.mix, tracks: Self.songs), now: 106)
        #expect(s.innerPage == .songs && s.tracks(in: Self.mix).count == 2 && s.inner.songs == nil)
        #expect(s.current == nil && s.stack == [Frame(screen: .main)])  // opening plays nothing
    }

    @Test func aFailedReadShowsCantReachAndOpeningAgainReadsAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedReadShowsCantReachAndOpeningAgainReadsAgain") }

        var s = mixInTheMiddle()
        send(&s, tap(s), now: 103)
        let first = s.inner.songs?.token ?? -1
        send(&s, .tracksLoaded(token: first, playlist: Self.mix, tracks: nil), now: 104)
        #expect(s.innerPage == .cantReach)
        send(&s, .albumClose, now: 105)
        let fx = send(&s, tap(s), now: 106)
        let second = s.inner.songs?.token ?? -1
        #expect(second != first && s.innerPage == .loading)
        #expect(fx.contains(.fetchTracks(token: second, playlist: Self.mix)))
        send(&s, .tracksLoaded(token: first, playlist: Self.mix, tracks: Self.songs), now: 107)  // late: dropped
        #expect(s.innerPage == .loading)
    }

    @Test func theBarsPlayOnAnUnreadEntryReadsThenPlaysItsFirstSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theBarsPlayOnAnUnreadEntryReadsThenPlaysItsFirstSong") }

        var s = mixInTheMiddle()
        #expect(s.innerBar == nil)
        let fx = send(&s, .barPlay, now: 103)
        let token = s.inner.songs?.token ?? -1
        #expect(fx.contains(.fetchTracks(token: token, playlist: Self.mix)) && s.current == nil)
        send(&s, .tracksLoaded(token: token, playlist: Self.mix, tracks: Self.songs), now: 104)
        #expect(s.current == TrackRef(playlist: Self.mix, track: "m1"))  // m0's file is missing
        #expect(s.stack.map(\.screen) == [.main] && s.inner.picked)  // no Now Playing
    }

    @Test func theBarsPlayWaitsNoMoreWhenAnotherEntryIsInTheMiddle() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theBarsPlayWaitsNoMoreWhenAnotherEntryIsInTheMiddle") }

        var s = mixInTheMiddle()
        send(&s, .barPlay, now: 103)
        let token = s.inner.songs?.token ?? -1
        send(&s, .flowTap(index: 0), now: 103.5)
        send(&s, .tracksLoaded(token: token, playlist: Self.mix, tracks: Self.songs), now: 104)
        #expect(s.current == nil && s.tracks(in: Self.mix).count == 2)
    }

    @Test func anUnreadAlbumReadsAsTheFrontsPanelAndWaitsForItsWholeList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anUnreadAlbumReadsAsTheFrontsPanelAndWaitsForItsWholeList") }

        var s = InnerAlbumsTests.wide()
        let id = s.coverFlowAlbums[0].id
        let fx = send(&s, .flowTap(index: 0), now: 100)
        let token = s.inner.songs?.token ?? -1
        #expect(fx.contains(.fetchTracks(token: token, playlist: id)))
        // #1259 (Jason's BUILD OK 15:57 JST 12-24): its library songs no longer show alone while
        // the whole list is read (before: `.songs`, from the albums list).
        #expect(s.innerPage == .loading && !s.tracks(in: id).isEmpty)
    }

    // #1259 (Jason 15:36 JST 12-24, build 179: "the album content will jump"; his BUILD OK 15:57
    // JST 12-24, spec design-review/iphone-cx/sideways/album-opens/spec.md): an album that opens
    // before its whole list was read shows the songs wait until the read ends, also when some
    // of its songs are in the library. The rows then come in once, with the count.

    /// Album 0 of `InnerAlbumsTests.wide()` (1 library song, "t0"), opened at 100 before its
    /// songs were read; and its whole list of 4 songs, t0 first.
    func openedUnread() -> (s: AppState, id: String, token: Int, whole: [Track]) {
        var s = InnerAlbumsTests.wide()
        let id = s.coverFlowAlbums[0].id
        let album = s.album(id)
        send(&s, .flowTap(index: 0), now: 100)
        #expect(s.inner.open && s.inner.songs?.list == id && s.tracks(in: id).count == 1)
        let whole = (0..<4).map { Track(id: $0 == 0 ? "t0" : "\(id)-\($0)", title: "s\($0)", artist: "a", duration: 100, album: album) }
        return (s, id, s.inner.songs?.token ?? -1, whole)
    }

    /// The spec's point 1. Before: 1 row for about 0.6 s, then 4 (red on 593ccdc, run 51528307352).
    @Test func anOpenAlbumShowsNoPartOfItsSongsWhileTheyAreRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOpenAlbumShowsNoPartOfItsSongsWhileTheyAreRead") }

        let o = openedUnread(), id = o.id, token = o.token, whole = o.whole
        var s = o.s
        let shownWhileRead = s.innerPage == .songs ? s.tracks(in: id).count : 0
        #expect(s.innerPage == .loading)  // its library song does not show alone
        send(&s, .tracksLoaded(token: token, playlist: id, tracks: whole), now: 100.6)
        #expect(s.innerPage == .songs && s.tracks(in: id).count == 4)
        #expect(shownWhileRead == 0 || shownWhileRead == 4, "\(shownWhileRead) rows while the read ran, then 4")
    }

    /// Point 3: songs read before show at once, with no wait, and no read starts.
    @Test func anAlbumReadBeforeShowsItsSongsAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumReadBeforeShowsItsSongsAtOnce") }

        let o = openedUnread(), id = o.id, token = o.token, whole = o.whole
        var s = o.s
        send(&s, .tracksLoaded(token: token, playlist: id, tracks: whole), now: 101)
        send(&s, .albumClose, now: 102)
        let fx = send(&s, .flowTap(index: 0), now: 103)
        #expect(s.inner.open && s.innerPage == .songs && s.tracks(in: id).count == 4 && s.inner.songs == nil)
        #expect(!fx.contains { if case .fetchTracks = $0 { true } else { false } })
    }

    /// Point 4: offline, the known songs show at once, as before.
    @Test func offlineAnOpenAlbumShowsItsKnownSongsAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offlineAnOpenAlbumShowsItsKnownSongsAtOnce") }

        var s = InnerAlbumsTests.wide()
        s.offlineBox.value.path = false  // no network, already known
        s.offlineBox.value.noNetwork = true
        let id = s.coverFlowAlbums[0].id
        send(&s, .flowTap(index: 0), now: 100)
        #expect(s.inner.open && s.innerPage == .songs && s.tracks(in: id).count == 1)
    }

    /// Point 5: a failed read shows the known songs; Can't Reach only when no song is known
    /// (`aFailedReadShowsCantReachAndOpeningAgainReadsAgain`).
    @Test func aFailedReadShowsTheKnownSongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedReadShowsTheKnownSongs") }

        let o = openedUnread(), id = o.id, token = o.token
        var s = o.s
        send(&s, .tracksLoaded(token: token, playlist: id, tracks: nil), now: 101)
        #expect(s.innerPage == .songs && s.tracks(in: id).count == 1)
    }

    /// Point 5: online, a read that takes 10 s shows the known songs; its late answer still
    /// fills the page.
    @Test func aReadOfTenSecondsShowsTheKnownSongsThenItsAnswer() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReadOfTenSecondsShowsTheKnownSongsThenItsAnswer") }

        let o = openedUnread(), id = o.id, token = o.token, whole = o.whole
        var s = o.s
        #expect(!s.tickDue(at: 100 + AppState.loadLimit - 0.1))
        send(&s, .tick, now: 100 + AppState.loadLimit - 0.1)
        #expect(s.innerPage == .loading)
        #expect(s.tickDue(at: 100 + AppState.loadLimit))
        send(&s, .tick, now: 100 + AppState.loadLimit)
        #expect(s.innerPage == .songs && s.tracks(in: id).count == 1)
        #expect(!s.tickDue(at: 100 + AppState.loadLimit + 1))  // once
        send(&s, .tracksLoaded(token: token, playlist: id, tracks: whole), now: 112)
        #expect(s.innerPage == .songs && s.tracks(in: id).count == 4)
    }

    @Test func withNoNetworkTheSongsReadShowsCantReachAfterTheLoadLimit() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withNoNetworkTheSongsReadShowsCantReachAfterTheLoadLimit") }

        var s = mixInTheMiddle()
        s.offlineBox.value.path = false  // the phone has no network, and the app already knows it
        s.offlineBox.value.noNetwork = true
        send(&s, tap(s), now: 103)
        send(&s, .tick, now: 103 + AppState.loadLimit - 0.1)
        #expect(s.innerPage == .loading)
        send(&s, .tick, now: 103 + AppState.loadLimit)
        #expect(s.innerPage == .cantReach)
    }

    @Test func anUnfoldCentersThePlaylistSongsLibraryAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anUnfoldCentersThePlaylistSongsLibraryAlbum") }

        // Codex on set #1188: a playlist song's album ID is made from its name and artist, not
        // the library album's ID; F1 centers the library album it joins, as the front's cover tap.
        var s = InnerAlbumsTests.apple()
        let target = "applemusic:album:3"
        let name = s.album(target)?.name ?? ""
        let song = Track(id: "p0", title: "p0", artist: "a", duration: 100, album: Album(id: "applemusic:album:other-name", name: name))
        s.library.append(Playlist(id: Self.mix, name: "Road Mix", tracks: [song]))
        s.loadedTracks.insert(Self.mix)
        s.coverFlowShows = .albumsOnly
        s.current = TrackRef(playlist: Self.mix, track: "p0")
        #expect(!name.isEmpty && s.coverFlowAlbums.contains { $0.id == target })
        send(&s, .screenShape(.wide), now: 100)
        #expect(s.innerAlbum?.id == target)
    }

    // Core 1d (Designer 2's answers, 12-23, and CTO note 3).

    @Test func aReadTheOfflineLimitCutStillFillsThePageWithItsLateAnswerAndPlaysNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReadTheOfflineLimitCutStillFillsThePageWithItsLateAnswerAndPlaysNothing") }

        var s = mixInTheMiddle()
        s.offlineBox.value.path = false  // no network, already known
        s.offlineBox.value.noNetwork = true
        send(&s, .barPlay, now: 103)  // reads, to play its first song
        let token = s.inner.songs?.token ?? -1
        send(&s, tap(s), now: 104)
        send(&s, .tick, now: 103 + AppState.loadLimit)
        #expect(s.innerPage == .cantReach)
        send(&s, .tracksLoaded(token: token, playlist: Self.mix, tracks: Self.songs), now: 115)
        #expect(s.innerPage == .songs && s.tracks(in: Self.mix).count == 2)
        #expect(s.current == nil)  // the person saw Can't Reach: nothing starts
    }

    @Test func selectOnTheOpenPagesCantReachReadsItsSongsAgainAndElseDoesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) selectOnTheOpenPagesCantReachReadsItsSongsAgainAndElseDoesNothing") }

        var s = mixInTheMiddle()
        send(&s, tap(s), now: 103)
        let first = s.inner.songs?.token ?? -1
        send(&s, .tracksLoaded(token: first, playlist: Self.mix, tracks: nil), now: 104)
        #expect(s.innerPage == .cantReach && s.innerRetries)
        let fx = send(&s, .select, now: 105)  // the page's Try Again
        let second = s.inner.songs?.token ?? -1
        #expect(second != first && s.innerPage == .loading)
        #expect(fx.contains(.fetchTracks(token: second, playlist: Self.mix)))
        send(&s, .tracksLoaded(token: second, playlist: Self.mix, tracks: Self.songs), now: 106)
        #expect(s.innerPage == .songs && !s.innerRetries)
        let stack = s.stack
        #expect(send(&s, .select, now: 107).isEmpty && s.stack == stack)  // no Try Again: dropped
    }

    @Test func anUnfoldCentersThePlaylistASongPlaysFromWhenTheStripShowsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anUnfoldCentersThePlaylistASongPlaysFromWhenTheStripShowsIt") }

        // Designer 2 (12-23): the playlist, when the song plays from one on the strip.
        var s = InnerAlbumsTests.apple()
        let song = Track(id: "p0", title: "p0", artist: "a", duration: 100, album: Album(id: "applemusic:album:3", name: "x"))
        s.library.append(Playlist(id: Self.mix, name: "Road Mix", tracks: [song]))
        s.loadedTracks.insert(Self.mix)
        s.coverFlowShows = .all
        s.current = TrackRef(playlist: Self.mix, track: "p0")
        send(&s, .screenShape(.wide), now: 100)
        #expect(s.innerAlbum?.id == Self.mix)
    }

    @Test func aToastShowsInTheBarAndNotWithNoBar() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aToastShowsInTheBarAndNotWithNoBar") }

        var s = mixInTheMiddle()
        send(&s, tap(s), now: 103)
        let token = s.inner.songs?.token ?? -1
        send(&s, .tracksLoaded(token: token, playlist: Self.mix, tracks: Self.songs), now: 104)
        send(&s, .songTap(row: 0), now: 105)  // m0's file is missing: its toast
        #expect(s.current == nil && s.innerBar != nil)
        #expect(s.innerToast == s.toast && !s.toast.isEmpty)
        send(&s, .tick, now: 107)  // the front's 1.8 s
        #expect(s.innerToast == nil)
        var none = InnerAlbumsTests.wide([])
        none.toast = "x"; none.toastUntil = 200
        #expect(none.innerBar == nil && none.innerToast == nil)
    }

    @Test func noHintOrTourTipShowsOnTheInnerScreenAndAWaitingToastShows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noHintOrTourTipShowsOnTheInnerScreenAndAWaitingToastShows") }

        var s = InnerAlbumsTests.wide()
        s.tourOn = true
        s.hint = .tourPlay; s.hintAt = 100
        s.heldToast = "Waiting"
        send(&s, .tick, now: 101)
        #expect(s.hint == nil && s.toast == "Waiting" && s.innerToast == "Waiting")  // in the bar
        #expect(!s.tourPlace)
    }

    @Test func aTapOnTheCenteredCoverDuringAGlideReadsThatEntry() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTapOnTheCenteredCoverDuringAGlideReadsThatEntry") }

        // Codex on #1181: the tap opens the cover under the finger, not the glide's target.
        var s = InnerAlbumsTests.wide()
        s.library.append(Playlist(id: Self.mix, name: "Road Mix", tracks: []))
        s.coverFlowShows = .all
        let i = s.coverFlowAlbums.firstIndex { $0.id == Self.mix } ?? -1
        #expect(i > 0)
        let shown = i - 1  // a cover the strip has not left yet, toward the mix
        if shown != 0 { send(&s, .flowTap(index: shown), now: 100) }  // at rest after 2 s
        send(&s, .flowTap(index: i), now: 102)  // a glide to the mix starts
        let fx = send(&s, .flowTap(index: shown), now: 102.01)  // the centered cover, still the old one
        #expect(s.inner.open && s.innerAlbum?.id == s.coverFlowAlbums[shown].id)
        #expect(!fx.contains(.fetchTracks(token: s.tok, playlist: Self.mix)))
        #expect(s.inner.songs?.list == s.coverFlowAlbums[shown].id)
    }

    @Test func aWideWindowOnTheWayToTheBackgroundLeavesNoTrace() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aWideWindowOnTheWayToTheBackgroundLeavesNoTrace") }

        // Builder 4's log: iOS gives the Duo's outer display a 951 x 669 window for about 3 s on
        // the way to the background. Wide, then short, with nothing touched: the stack, the song,
        // F3's pick and F4's keep are as before. Only F1's middle is set, and the next unfold sets it again.
        var s = InnerAlbumsTests.apple()
        s.stack.append(Frame(screen: .settings))
        let before = s
        let fx = send(&s, .screenShape(.wide), .screenShape(.short), now: 100)
        // The albums list was read: the inner screen starts no read (the launch read-ahead's
        // quiet playlist read runs after any action, as before).
        #expect(!fx.contains { if case .fetchTracks = $0 { true } else { false } } && s.inner.load == nil)
        #expect(s.stack == before.stack && s.current == before.current && s.phoneScreen == .short)
        var clean = s.inner
        clean.middle = nil
        clean.movedAt = 0  // #1259 way B: the unfold's time only (the strip's rest starts there)
        #expect(clean == InnerAlbums() && !s.inner.picked && !s.inner.keepMiddle)
        // Never read: the albums read starts in that window, as at any unfold. Its answer fills
        // the list as any read's, and nothing shows.
        var unread = InnerAlbumsTests.apple()
        unread.loadedTracks = []
        let read = send(&unread, .screenShape(.wide), .screenShape(.short), now: 100)
        #expect(read.contains(.fetchTracks(token: unread.inner.load?.token ?? -1, playlist: Playlist.libraryID)))
        #expect(unread.stack == [Frame(screen: .main)])
    }

    /// Codex on the Core set (12-23): a failed read stays after the same entry's songs were read
    /// elsewhere (the outer Cover Flow, after a fold). Back wide, the page shows the songs, not
    /// Can't Reach, and Try Again has nothing to do.
    @Test func aFailedReadGivesWayWhenTheSongsWereReadElsewhere() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedReadGivesWayWhenTheSongsWereReadElsewhere") }

        var s = mixInTheMiddle()
        send(&s, tap(s), now: 103)
        let token = s.inner.songs?.token ?? -1
        send(&s, .tracksLoaded(token: token, playlist: Self.mix, tracks: nil), now: 104)
        #expect(s.innerPage == .cantReach)
        send(&s, .screenShape(.tall), now: 105)
        // The front's own read of the same playlist, as its `.tracksLoaded` leaves it.
        if let i = s.library.firstIndex(where: { $0.id == Self.mix }) { s.library[i].tracks = Self.songs }
        s.loadedTracks.insert(Self.mix)
        send(&s, .screenShape(.wide), now: 106)
        #expect(s.innerAlbum?.id == Self.mix)
        if !s.inner.open { send(&s, tap(s), now: 107) }
        #expect(s.inner.open && s.innerPage == .songs && !s.innerRetries)
        send(&s, .albumClose, now: 108)
        send(&s, tap(s), now: 109)  // read before: the old failure is gone
        #expect(s.innerPage == .songs && s.inner.songs == nil)
    }
}
