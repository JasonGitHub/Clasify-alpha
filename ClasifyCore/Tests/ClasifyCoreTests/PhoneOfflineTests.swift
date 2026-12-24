import Testing
@testable import ClasifyCore

/// CLA-365 (Jason "ok approved, build this" 01:57 JST 12-18, "yes" 01:58 JST): the iPhone's
/// Offline Mode. Offline = the Settings row is On, or no network for 3 s; offline, every list
/// shows downloaded music only and an open list changes at once; toasts only on automatic
/// changes; a list loads 10 s at most. The Mac keeps its own `offline`.
@Suite struct PhoneOfflineTests {
    /// The phone on the main menu, with Liked Songs (l0, l1) and Focus (f0 to f7) read.
    func phone() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        s.library = library
        s.loadedTracks = [Playlist.likedSongsID, "focus"]
        s.toast = ""
        return s
    }

    /// Downloaded: Focus f1 and f3, Liked Songs l1.
    let some = DownloadedSet(songs: ["f1", "f3", "l1"])

    /// The network goes at `at` and the 3 s pass.
    func goOffline(_ s: inout AppState, at: Double) {
        send(&s, .networkPath(satisfied: false), now: at)
        send(&s, .tick, now: at + AppState.offlineWait)
    }

    /// A network that held at 10 to 13 (the app saw it), as at a normal open.
    func online(_ s: inout AppState) {
        send(&s, .networkPath(satisfied: true), now: 10)
        send(&s, .tick, now: 13)
        s.toast = ""
    }

    @Test func onlyThePhoneHasOfflineMode() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasOfflineMode") }

        #expect(Features(.phone).offlineMode && !Features(.mac).offlineMode && !Features(.macStore).offlineMode)
        var mac = mainMenu()
        send(&mac, .networkPath(satisfied: false), now: 10)
        send(&mac, .tick, now: 20)
        #expect(!mac.isOffline && !mac.offline && !mac.rows(for: Frame(screen: .settings)).contains(.offlineMode))
        #expect(!Action.networkPath(satisfied: true).isUserInput && !Action.downloadedRead(nil).isUserInput)
    }

    @Test func theRowIsRightAfterRepeatAndFlipsWithNoToast() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRowIsRightAfterRepeatAndFlipsWithNoToast") }

        var s = phone()
        s.words = .appleMusic
        let rows = s.rows(for: Frame(screen: .settings))
        let at = rows.firstIndex(of: .offlineMode)
        #expect(at.map { rows[$0 - 1] } == .repeatMode && at.map { rows[$0 + 1] } == .settingsGroup(.music))  // CLA-373: the groups follow
        #expect(!s.offlineSetting && !s.isOffline)  // Off by default
        s.stack.append(Frame(screen: .settings))
        s.top.sel = at ?? -1
        send(&s, .select)
        #expect(s.offlineSetting && s.isOffline && s.settings.offlineMode && s.toast.isEmpty)
        send(&s, .select)
        #expect(!s.offlineSetting && !s.isOffline && s.toast.isEmpty)
    }

    @Test func onIsSavedOffWritesNothingAndTheMacNeverTakesIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onIsSavedOffWritesNothingAndTheMacNeverTakesIt") }

        let store = FakeSettings()
        var saved = Settings()
        saved.offlineMode = true
        saved.save(to: store)
        #expect(store.values["settings.offlineMode"] == "true")
        var s = phone()
        s.settings = Settings(from: store)
        #expect(s.offlineSetting && s.isOffline)
        saved.offlineMode = false
        saved.save(to: store)
        #expect(store.values["settings.offlineMode"] == nil && !Settings(from: store).offlineMode)
        store.values["settings.offlineMode"] = "true"
        var mac = mainMenu()
        mac.settings = Settings(from: store)
        #expect(!mac.offlineSetting && !mac.isOffline)
    }

    @Test func theNetworkCountsAfterThreeSecondsBothWaysWithAToast() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNetworkCountsAfterThreeSecondsBothWaysWithAToast") }

        var s = phone()
        online(&s)
        send(&s, .networkPath(satisfied: false), now: 20)
        #expect(!s.offlineDue(at: 22.9))
        send(&s, .tick, now: 22.9)
        #expect(!s.isOffline && s.toast.isEmpty)
        #expect(s.offlineDue(at: 23))
        send(&s, .tick, now: 23)
        #expect(s.isOffline && s.toast == "You’re offline right now")
        s.toast = ""
        send(&s, .networkPath(satisfied: true), now: 30)
        send(&s, .tick, now: 32.9)
        #expect(s.isOffline && s.toast.isEmpty)
        send(&s, .tick, now: 33)
        #expect(!s.isOffline && s.toast == "You’re back online")
    }

    @Test func aLossShorterThanThreeSecondsChangesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLossShorterThanThreeSecondsChangesNothing") }

        var s = phone()
        online(&s)
        send(&s, .networkPath(satisfied: false), now: 20)
        send(&s, .networkPath(satisfied: true), now: 22)
        send(&s, .tick, now: 26)
        #expect(!s.isOffline && s.toast.isEmpty && !s.offlineDue(at: 40))
    }

    @Test func noToastWhileTheSettingIsOnNorAtAnOpenWithNoNetwork() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noToastWhileTheSettingIsOnNorAtAnOpenWithNoNetwork") }

        var s = phone()
        s.offlineSetting = true
        online(&s)
        goOffline(&s, at: 20)
        #expect(s.isOffline && s.toast.isEmpty)
        send(&s, .networkPath(satisfied: true), now: 30)
        send(&s, .tick, now: 33)
        #expect(s.isOffline && s.toast.isEmpty)  // the setting holds it offline with any network
        var open = phone()
        goOffline(&open, at: 1)  // the first path: no network (CTO Q3)
        #expect(open.isOffline && open.toast.isEmpty)
    }

    @Test func offlineTheListsShowDownloadedSongsOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offlineTheListsShowDownloadedSongsOnly") }

        var s = phone()
        s.offlineSetting = true
        #expect(s.tracks(in: "focus").count == 8)  // no set yet: no filter (CTO Q1)
        send(&s, .downloadedRead(some))
        #expect(s.downloadedOnly && s.tracks(in: "focus").map(\.id) == ["f1", "f3"])
        #expect(s.tracks(in: Playlist.likedSongsID).map(\.id) == ["l1"])
        #expect(s.library.first { $0.id == "focus" }?.tracks.count == 8)  // the read songs stay
        send(&s, .downloadedRead(nil))  // a read that failed keeps the last set
        #expect(s.tracks(in: "focus").map(\.id) == ["f1", "f3"])
        s.offlineSetting = false
        #expect(!s.downloadedOnly && s.tracks(in: "focus").count == 8)
    }

    @Test func aPlaylistRowCarriesTheCatalogIDOfADownloadedSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlaylistRowCarriesTheCatalogIDOfADownloadedSong") }

        var s = phone()
        s.library[1].tracks[5].id = "cat5"  // the playlist's row of a catalog song
        s.offlineSetting = true
        send(&s, .downloadedRead(DownloadedSet(songs: ["lib5", "cat5"])))
        #expect(s.tracks(in: "focus").map(\.id) == ["cat5"])
    }

    @Test func playlistsAndArtistsShowWithADownloadedSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playlistsAndArtistsShowWithADownloadedSong") }

        var s = phone()
        let chill = Playlist(id: "chill", name: "Chill", tracks: [], trackCount: 3)  // not read
        let jazz = Playlist(id: "jazz", name: "Jazz", tracks: [], trackCount: 3)
        s.library += [chill, jazz]
        s.artists = [Playlist(id: "ar:1", name: "Björk", tracks: []), Playlist(id: "ar:2", name: "Eno", tracks: []),
                     Playlist(id: "ar:3", name: "Moby", tracks: [])]
        s.artistsLoaded = true
        s.offlineSetting = true
        send(&s, .downloadedRead(DownloadedSet(songs: ["f1"], playlists: ["chill"], artists: ["ar:3"], artistNames: ["bjork"])))
        #expect(s.rows(for: Frame(screen: .playlists)) == [.playlist("focus"), .playlist("chill")])
        #expect(s.rows(for: Frame(screen: .artists)) == [.artist("ar:1"), .artist("ar:3")])
        s.offlineSetting = false
        #expect(s.rows(for: Frame(screen: .playlists)) == [.playlist("focus"), .playlist("chill"), .playlist("jazz")])
        #expect(s.rows(for: Frame(screen: .artists)).count == 3)
    }

    @Test func anOutsideArtistShowsItsDownloadedSongsButKeepsAllItsSongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOutsideArtistShowsItsDownloadedSongsButKeepsAllItsSongs") }

        // Codex on #1000: a library refresh stores `outsideArtistSongs` into the library, so it
        // must never be filtered; only the rows are.
        var s = OutsideArtistsTests().state()
        s.platform = .phone
        let dan = OutsideArtistsTests.steelyDan
        s.offlineSetting = true
        send(&s, .downloadedRead(DownloadedSet(songs: ["applemusic:song:aja1"])))
        #expect(s.tracks(in: dan).map(\.id) == ["applemusic:song:aja1"])
        #expect(s.outsideArtistSongs(dan).map(\.id) == ["applemusic:song:aja1", "applemusic:song:aja2"])
        #expect(s.artistRows.contains { $0.id == OutsideArtistsTests.abba })
    }

    @Test func theMainMenuCoversComeFromDownloadedAlbumsOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMainMenuCoversComeFromDownloadedAlbumsOnly") }

        // Codex on #1000: the art pool follows the filter (Jason "yes" 01:58 JST: main menu covers too).
        var s = withCoverFlow(tenAlbums)
        s.platform = .phone
        s.library[0].tracks = s.library[0].tracks.map { var t = $0; t.coverID = "c" + t.id; return t }
        #expect(s.artPool.count == 10)
        s.offlineSetting = true
        send(&s, .downloadedRead(DownloadedSet(songs: ["t2", "t5"])))
        #expect(Set(s.artPool.compactMap(\.coverID)) == ["ct2", "ct5"])
        #expect(s.mainArt.allSatisfy { ["ct2", "ct5"].contains($0.coverID ?? "") })
        s.offlineSetting = false
        #expect(s.artPool.count == 10)
    }

    @Test func coverFlowRemembersTheAlbumItMovedTo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowRemembersTheAlbumItMovedTo") }

        // Codex on #1000: `keepCoverFlow` must not bring back the album the filter took away.
        var s = withCoverFlow(tenAlbums)
        s.platform = .phone
        let gone = s.coverFlowAlbums.firstIndex { $0.name == "Gold" } ?? 0
        s.stack.append(Frame(screen: .coverFlow))
        s.top.sel = gone
        s.coverFlowAlbum = s.coverFlowAlbums[gone].id
        s.offlineSetting = true
        send(&s, .downloadedRead(DownloadedSet(songs: ["t2", "t5"])))
        #expect(s.coverFlowAlbums.indices.contains(s.top.sel))
        #expect(s.coverFlowAlbum == s.coverFlowAlbums[s.top.sel].id)
    }

    @Test func anAccountChangeForgetsTheDownloadedSetButKeepsTheSetting() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAccountChangeForgetsTheDownloadedSetButKeepsTheSetting") }

        // Codex on #1000: the set was the old account's.
        var s = playing(2)
        s.platform = .phone
        s.service = .appleMusic
        s.offlineSetting = true
        send(&s, .downloadedRead(some))
        #expect(s.downloaded != nil)
        send(&s, .accountChanged)
        #expect(s.downloaded == nil && s.offlineSetting && !s.downloadedOnly)
    }

    @Test func albumsAndCoverFlowShowAlbumsWithADownloadedSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) albumsAndCoverFlowShowAlbumsWithADownloadedSong") }

        var s = withCoverFlow(tenAlbums)
        s.platform = .phone
        s.offlineSetting = true
        send(&s, .downloadedRead(DownloadedSet(songs: ["t2", "t5"])))  // Aja, Clouds
        #expect(s.albums.map(\.name) == ["Aja", "Clouds"] && s.coverFlowAlbums.count == 2)
        s.offlineSetting = false
        #expect(s.albums.count == 10)
    }

    @Test func anOpenListChangesAtOnceAndKeepsTheSelectedSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOpenListChangesAtOnceAndKeepsTheSelectedSong") }

        var s = phone()
        online(&s)
        send(&s, .downloadedRead(some))
        send(&s, openFocus(1))
        send(&s, .wheel(3))  // f3
        #expect(s.top.screen == .tracks(playlist: "focus") && s.top.sel == 3)
        goOffline(&s, at: 20)
        #expect(s.rows(for: s.top) == [.track("f1"), .track("f3")] && s.top.sel == 1 && s.top.off == 0)
        send(&s, .networkPath(satisfied: true), now: 30)
        send(&s, .tick, now: 33)
        #expect(s.rows(for: s.top).count == 8 && s.top.sel == 3)  // back online: the same song
    }

    @Test func aSelectedSongThatIsNotDownloadedGoesToTheTop() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSelectedSongThatIsNotDownloadedGoesToTheTop") }

        var s = phone()
        send(&s, .downloadedRead(some))
        send(&s, openFocus(1))
        send(&s, .wheel(6))  // f6: not downloaded
        s.top.off = 2
        goOffline(&s, at: 20)
        #expect(s.top.sel == 0 && s.top.off == 0)
    }

    @Test func holdCenterOfflineGivesTheToastAndAddsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) holdCenterOfflineGivesTheToastAndAddsNothing") }

        var s = playing(2)
        s.platform = .phone
        s.service = .appleMusic
        s.hasLibraryWriter = true
        s.offlineSetting = true
        s.toast = ""
        let fx = send(&s, .holdCenter)
        #expect(s.toast == "You’re offline right now" && !fx.contains { if case .addToLibrary = $0 { true } else { false } })
    }

    @Test func aListLoadsTenSecondsAtMostWithNoNetworkThenCantReachShows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aListLoadsTenSecondsAtMostWithNoNetworkThenCantReachShows") }

        var s = phone()
        s.loadedTracks = []
        s.library = []
        send(&s, .networkPath(satisfied: false), now: 99)
        send(&s, .wheel(1), .select, now: 100)  // Playlists: its read runs
        #expect(s.top.screen == .playlists && s.top.loading)
        send(&s, .tick, now: 109.9)
        #expect(s.top.loading && !s.offlineDue(at: 109.9))
        #expect(s.offlineDue(at: 110))
        send(&s, .tick, now: 110)
        #expect(!s.top.loading && s.top.error)
        send(&s, .select, now: 112)  // Center tries again, as built
        #expect(s.top.screen == .playlists && s.top.loading && !s.top.error)
        send(&s, .tick, now: 121.9)
        #expect(s.top.loading)  // a new 10 s
        var mac = mainMenu()
        send(&mac, .networkPath(satisfied: false), now: 99)
        send(&mac, .wheel(1), .select, now: 100)
        send(&mac, .tick, now: 200)
        #expect(mac.top.loading)  // the Mac: as built
    }

    @Test func aLongReadWithANetworkIsNeverCut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLongReadWithANetworkIsNeverCut") }

        // CTO Q8 on #1000: a big library's first read can pass 10 s on a good network.
        var s = phone()
        s.loadedTracks = []
        s.library = []
        online(&s)
        send(&s, .wheel(1), .select, now: 100)
        send(&s, .tick, now: 130)
        #expect(s.top.loading && !s.top.error && !s.offlineDue(at: 130))
        // The path goes mid-read: the 10 s count from then.
        send(&s, .networkPath(satisfied: false), now: 131)
        send(&s, .tick, now: 140.9)
        #expect(s.top.loading)
        send(&s, .tick, now: 141)
        #expect(s.top.error && !s.top.loading)
    }

    @Test func aLateAnswerAfterCantReachStillFillsTheList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLateAnswerAfterCantReachStillFillsTheList") }

        // CTO Q8 on #1000: the read that the limit cut still fills the list when it comes.
        var s = phone()
        s.loadedTracks = []
        s.library = []
        send(&s, .networkPath(satisfied: false), now: 99)
        send(&s, .wheel(1), .select, now: 100)
        let token = s.top.token
        send(&s, .tick, now: 110)
        #expect(s.top.error)
        send(&s, .playlistsLoaded(token: token, playlists: library), now: 115)
        #expect(s.top.screen == .playlists && !s.top.loading && !s.top.error)
        #expect(!s.rows(for: s.top).isEmpty)
        // A late answer to a read that was tried again is dropped, as built.
        var t = phone()
        t.loadedTracks = []
        t.library = []
        send(&t, .networkPath(satisfied: false), now: 99)
        send(&t, .wheel(1), .select, now: 100)
        let old = t.top.token
        send(&t, .tick, now: 110)
        send(&t, .select, now: 112)
        #expect(t.top.loading && t.top.token != old)
        send(&t, .playlistsLoaded(token: old, playlists: library), now: 113)
        #expect(t.top.loading)
    }
}
