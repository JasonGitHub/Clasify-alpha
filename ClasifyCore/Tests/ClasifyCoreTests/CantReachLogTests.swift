import Testing
@testable import ClasifyCore

/// #1292 (log only): one play log line each time a Can't Reach look first shows, with its
/// screen, its reason, the network path and the library kind.
@MainActor @Suite struct CantReachLogTests {
    @Test func theFrontListWhenItsReadFailedAndWhenTheLoadLimitCutIt() {
        var log = CantReachLog()
        var s = PhoneOfflineTests().phone()
        s.loadedTracks = []
        s.library = []
        send(&s, .networkPath(satisfied: true), now: 99)
        send(&s, .wheel(1), .select, now: 100)  // Playlists: its read runs
        #expect(log.lines(for: s, now: 100, fake: false).isEmpty)
        send(&s, .playlistsLoaded(token: s.top.token, playlists: nil), now: 101)
        #expect(s.top.error)
        #expect(log.lines(for: s, now: 101, fake: false) == ["cant reach: front list, read failed, network path yes, library real"])
        #expect(log.lines(for: s, now: 102, fake: false).isEmpty)  // once per showing
        // Center tries again with no network; the 10 s limit cuts the read.
        send(&s, .networkPath(satisfied: false), now: 103)
        send(&s, .select, now: 104)
        #expect(s.top.loading && log.lines(for: s, now: 104, fake: true).isEmpty)
        send(&s, .tick, now: 114)
        #expect(s.top.error)
        #expect(log.lines(for: s, now: 114, fake: true) == ["cant reach: front list, 10 s cut, network path no, library fake"])
    }

    @Test func theDuoAlbumScreenWhenItsReadFailedAndWhenTheLoadLimitCutIt() {
        var log = CantReachLog()
        var (s, _) = InnerAlbumReadTests().unfoldedUnread()
        send(&s, .tracksLoaded(token: s.inner.load?.token ?? -1, playlist: Playlist.libraryID, tracks: nil), now: 102)
        #expect(s.innerLook == .cantReach)
        #expect(log.lines(for: s, now: 102, fake: false) == ["cant reach: Duo albums, read failed, network path not known, library real"])
        #expect(log.lines(for: s, now: 103, fake: false).isEmpty)
        log = CantReachLog()  // another app run: its read has the same token
        var (t, _) = InnerAlbumReadTests().unfoldedUnread()
        t.offlineBox.value.path = false
        t.offlineBox.value.noNetwork = true
        send(&t, .tick, now: 100 + AppState.loadLimit)
        #expect(t.innerLook == .cantReach)
        #expect(log.lines(for: t, now: 110, fake: false) == ["cant reach: Duo albums, 10 s cut, network path no, library real"])
    }

    @Test func theDuoSongPageWhenItsReadFailedAndWhenTheLoadLimitCutIt() {
        var log = CantReachLog()
        let page = InnerSongReadTests()
        var s = page.mixInTheMiddle()
        send(&s, page.tap(s), now: 103)
        send(&s, .tracksLoaded(token: s.inner.songs?.token ?? -1, playlist: InnerSongReadTests.mix, tracks: nil), now: 104)
        #expect(s.innerPage == .cantReach)
        #expect(log.lines(for: s, now: 104, fake: false) == ["cant reach: Duo song page, read failed, network path not known, library real"])
        log = CantReachLog()  // another app run: its read has the same token
        var t = page.mixInTheMiddle()
        t.offlineBox.value.path = false
        t.offlineBox.value.noNetwork = true
        send(&t, page.tap(t), now: 103)
        send(&t, .tick, now: 103 + AppState.loadLimit)
        #expect(t.innerPage == .cantReach)
        #expect(log.lines(for: t, now: 113, fake: false) == ["cant reach: Duo song page, 10 s cut, network path no, library real"])
    }

    @Test func theFrontAndItsToastsCountOnlyWhileTheInnerScreenDoesNotShow() {
        // Codex on #1350: the front list's error kept under the Duo's inner screen is not showing.
        var log = CantReachLog()
        var s = InnerAlbumsTests.wide()
        s.stack[0].error = true
        s.toast = "Can’t reach \(s.words.service)"
        s.toastUntil = 101.8
        #expect(s.innerShows && s.innerToast != nil)
        // Codex round 2: the inner screen's bar shows the toast, so it counts; the front list does not.
        #expect(log.lines(for: s, now: 100, fake: false) == ["cant reach: toast, read failed, network path not known, library real"])
        send(&s, .screenShape(.tall), now: 100.5)
        #expect(!s.innerShows && s.top.error)
        // The same toast moves to the front: no second toast line.
        #expect(log.lines(for: s, now: 101, fake: false) == ["cant reach: front list, read failed, network path not known, library real"])
        // Wide again and back: a new showing, a new line.
        send(&s, .screenShape(.wide), now: 102)
        #expect(log.lines(for: s, now: 102, fake: false).isEmpty)
        send(&s, .screenShape(.tall), now: 103)
        #expect(log.lines(for: s, now: 103, fake: false) == ["cant reach: front list, read failed, network path not known, library real"])
    }

    @Test func theToastOncePerToast() {
        var log = CantReachLog()
        var s = PhoneOfflineTests().phone()
        s.toast = "Can’t reach \(s.words.service)"
        s.toastUntil = 101.8
        #expect(log.lines(for: s, now: 100, fake: false) == ["cant reach: toast, read failed, network path not known, library real"])
        #expect(log.lines(for: s, now: 101, fake: false).isEmpty)
        #expect(log.lines(for: s, now: 102, fake: false).isEmpty)  // gone
        s.toastUntil = 103.8  // the next one
        #expect(log.lines(for: s, now: 102, fake: false).count == 1)
        s.toast = "You’re offline right now"
        s.toastUntil = 105.8
        #expect(log.lines(for: s, now: 104, fake: false).isEmpty)  // another toast
    }
}
