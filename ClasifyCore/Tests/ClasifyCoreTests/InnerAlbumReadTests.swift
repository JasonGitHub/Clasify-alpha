import Testing
@testable import ClasifyCore

/// The URLs a fake opener was asked for.
@MainActor final class Opened { var urls: [String] = [] }

/// #1170: the Duo inner display's albums read (Loading, Can't Reach, Try Again) and its
/// "Open Apple Music" button (No Albums Yet).
@MainActor @Suite struct InnerAlbumReadTests {
    /// Apple Music on the phone with the albums list never read, unfolded: the effects of the unfold.
    func unfoldedUnread() -> (state: AppState, effects: [Effect]) {
        var s = InnerAlbumsTests.apple()
        s.loadedTracks = []
        let fx = send(&s, .screenShape(.wide), now: 100)
        return (s, fx)
    }

    @Test func anUnfoldWithTheAlbumsNeverReadReadsThemOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anUnfoldWithTheAlbumsNeverReadReadsThemOnce") }

        var (s, fx) = unfoldedUnread()
        let token = s.inner.load?.token
        #expect(token != nil && s.innerLook == .loading)
        #expect(fx.contains(.fetchTracks(token: token ?? -1, playlist: Playlist.libraryID)))
        // No second read while it runs.
        let more = send(&s, .flowDrag(travel: 1), now: 101)
        #expect(!more.contains { if case .fetchTracks = $0 { true } else { false } } && s.inner.load?.token == token)
        // Its answer: the albums.
        let tracks = s.library[0].tracks
        send(&s, .tracksLoaded(token: token ?? -1, playlist: Playlist.libraryID, tracks: tracks), now: 102)
        #expect(s.innerLook == .albums && s.inner.load?.failed == false)
        #expect(s.stack == [Frame(screen: .main)])  // the outer did not change
    }

    @Test func anUnfoldWithTheAlbumsReadStartsNoRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anUnfoldWithTheAlbumsReadStartsNoRead") }

        var s = InnerAlbumsTests.apple()
        let fx = send(&s, .screenShape(.wide), now: 100)
        #expect(s.inner.load == nil && !fx.contains { if case .fetchTracks = $0 { true } else { false } })
    }

    @Test func aFailedReadShowsCantReachAndTryAgainReadsAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedReadShowsCantReachAndTryAgainReadsAgain") }

        var (s, _) = unfoldedUnread()
        let first = s.inner.load?.token ?? -1
        send(&s, .tracksLoaded(token: first, playlist: Playlist.libraryID, tracks: nil), now: 102)
        #expect(s.innerLook == .cantReach && s.innerBar == nil)
        let fx = send(&s, .select, now: 103)  // Try Again
        let second = s.inner.load?.token ?? -1
        #expect(second != first && s.innerLook == .loading)
        #expect(fx.contains(.fetchTracks(token: second, playlist: Playlist.libraryID)))
        // A late answer of the first read changes nothing.
        let tracks = s.library[0].tracks
        send(&s, .tracksLoaded(token: first, playlist: Playlist.libraryID, tracks: tracks), now: 104)
        #expect(s.innerLook == .loading)
        send(&s, .tracksLoaded(token: second, playlist: Playlist.libraryID, tracks: tracks), now: 105)
        #expect(s.innerLook == .albums && s.stack == [Frame(screen: .main)])
    }

    @Test func withNoNetworkTheReadShowsCantReachAfterTheFrontsLoadLimit() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withNoNetworkTheReadShowsCantReachAfterTheFrontsLoadLimit") }

        var (s, _) = unfoldedUnread()
        s.offlineBox.value.path = false  // the phone has no network, and the app already knows it
        s.offlineBox.value.noNetwork = true
        #expect(s.features.offlineMode && !s.offlineDue(at: 100 + AppState.loadLimit - 0.1))
        #expect(s.offlineDue(at: 100 + AppState.loadLimit))
        send(&s, .tick, now: 100 + AppState.loadLimit)
        #expect(s.innerLook == .cantReach)
        // With a network the read waits for its answer.
        var (t, _) = unfoldedUnread()
        t.offlineBox.value.path = true
        send(&t, .tick, now: 100 + AppState.loadLimit)
        #expect(t.innerLook == .loading)
    }

    @Test func theInnerReadCountsOnlyTheTimeWithNoNetwork() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theInnerReadCountsOnlyTheTimeWithNoNetwork") }

        // Codex on #1181: as the front's clock, the time spent reading online does not count.
        var (s, _) = unfoldedUnread()
        send(&s, .networkPath(satisfied: true), now: 100)
        send(&s, .tick, now: 115)
        #expect(s.innerLook == .loading)
        send(&s, .networkPath(satisfied: false), now: 116)
        send(&s, .tick, now: 116 + AppState.loadLimit - 0.1)
        #expect(s.innerLook == .loading)
        send(&s, .tick, now: 116 + AppState.loadLimit)
        #expect(s.innerLook == .cantReach)
    }

    @Test func offlineWithNothingDownloadedShowsNoDownloadsAndItsButtonOpensTheMusicApp() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offlineWithNothingDownloadedShowsNoDownloadsAndItsButtonOpensTheMusicApp") }

        var s = InnerAlbumsTests.apple()
        s.offlineSetting = true
        s.offlineBox.value.downloaded = DownloadedSet(songs: [])  // nothing downloaded
        send(&s, .screenShape(.wide))
        #expect(s.coverFlowAlbums.isEmpty && s.innerLook == .noDownloads)
        #expect(send(&s, .openMusicApp) == [.openMusicApp])
        var none = InnerAlbumsTests.apple([])
        none.offlineSetting = true
        send(&none, .screenShape(.wide))
        #expect(none.innerLook == .noDownloads)  // online it is No Albums Yet (the test below)
    }

    @Test func noAlbumsOpensTheMusicAppAndNoOtherLookDoes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noAlbumsOpensTheMusicAppAndNoOtherLookDoes") }

        var empty = InnerAlbumsTests.wide([])
        #expect(empty.innerLook == .noAlbums)
        #expect(send(&empty, .openMusicApp) == [.openMusicApp])
        var albums = InnerAlbumsTests.wide()
        #expect(!send(&albums, .openMusicApp).contains(.openMusicApp))
        var front = InnerAlbumsTests.apple()
        front.library[0].tracks = []
        #expect(!send(&front, .openMusicApp).contains(.openMusicApp))  // not unfolded
    }

    /// The store with No Albums Yet on the inner, a fake opener that answers `answer`.
    func openMusic(answer: Bool) -> (opened: [String], log: String) {
        let library = FakeLibrary()
        library.words = .appleMusic  // the Store takes the library's words
        let store = Store(player: FakePlayer(), library: library, state: InnerAlbumsTests.wide([]),
                          env: Dependencies(now: { 100 }, random: { _ in 0 }), platform: .phone)
        let log = PlayLog()
        log.start()
        store.playLog = log
        let opened = Opened()
        store.onOpenURL = { url, done in
            opened.urls.append(url)
            done(url == Store.musicAppURL ? answer : true)
        }
        store.send(.openMusicApp)
        return (opened.urls, log.text)
    }

    @Test func theMusicAppOpensAndWithNoMusicAppItsAppStorePage() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMusicAppOpensAndWithNoMusicAppItsAppStorePage") }

        let installed = openMusic(answer: true)
        #expect(installed.opened == ["music://"])
        #expect(installed.log.contains("open music app: opened"))
        let missing = openMusic(answer: false)
        #expect(missing.opened == ["music://", "https://apps.apple.com/app/apple-music/id1108187390"])
        #expect(missing.log.contains("open music app: no music app, app store page"))
    }
}
