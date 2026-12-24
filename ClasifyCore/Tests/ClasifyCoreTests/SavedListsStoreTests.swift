import Foundation
import Testing
@testable import ClasifyCore

/// Saved library lists, PR 2 (Jason "yes do this" 15:34 JST 12-19): the store shows the lists
/// from the file at launch where no read answered yet, and each first read replaces its list in
/// place. The reads of today all still run. The iPhone only.
@Suite struct SavedListsStoreTests {
    typealias M = SavedListsTests
    static let file = SavedLists.build(M.lists, read: M.read)
    static let playlistsKey = AppState.readKey(.playlists)

    /// Signed in on the phone's main menu with Apple Music. Nothing is read yet.
    func launched(_ platform: Platform = .phone) -> AppState {
        var s = AppState(platform: platform)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        if platform == .phone { s.savedListsBox.value.testOn = true }  // off in the app since 19:38 JST 12-19; the code stays tested
        return s
    }

    /// The launch's check of the stored login runs (attempt 1).
    func restoring() -> AppState {
        var s = launched()
        s.signedIn = false; s.restoring = true; s.authAttempt = 1
        return s
    }

    func reads(_ fx: [Effect]) -> [String] {
        fx.compactMap { if case .readArtTracks(_, let id) = $0 { id } else { nil } }
    }

    /// The quiet read of `id` that runs answers `tracks`.
    @discardableResult func answer(_ s: inout AppState, _ id: String, _ tracks: [Track]?) -> [Effect] {
        if s.artReads[id] == nil { s.artTok += 1; s.artReads[id] = s.artTok }
        return send(&s, .artTracksRead(token: s.artReads[id] ?? -1, playlist: id, tracks: tracks))
    }

    /// Jason 19:38 JST 12-19: the saved lists are off on the iPhone too (no gain for the slow
    /// screens, and the row swap after the fresh read looks bad). The code stays, tested with
    /// the switch on (`launched()`).
    @Test func theSavedListsAreOffEverywhere() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSavedListsAreOffEverywhere") }

        #expect(!Features(.phone).savedLists)
        #expect(!Features(.mac).savedLists && !Features(.macStore).savedLists)
        var s = launched(.mac)
        send(&s, .listsRemembered(Self.file))
        #expect(s.library.isEmpty && !s.playlistsLoaded && s.listsFromFile.isEmpty)
    }

    /// Off: a launch with a file present shows the loading screens as before build 142, not the
    /// file's lists, and the reads of today run.
    @Test func withTheSwitchOffALaunchWithAFileShowsLoading() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withTheSwitchOffALaunchWithAFileShowsLoading") }

        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        let fx = send(&s, .listsRemembered(Self.file))
        #expect(s.library.isEmpty && !s.playlistsLoaded && s.loadedTracks.isEmpty && s.listsFromFile.isEmpty)
        #expect(fx.contains { if case .readArtTracks(_, Playlist.libraryID) = $0 { true } else { false } })
        s.top.sel = s.rows(for: s.top).firstIndex(of: .playlists) ?? -1
        send(&s, .select)
        #expect(s.top.screen == .playlists && s.top.loading)
    }

    @Test func theFileIsNotUserInput() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFileIsNotUserInput") }

        #expect(!Action.listsRemembered(Self.file).isUserInput)
    }

    // MARK: - Launch

    @Test func theFileFillsOnlyTheListsNoReadAnswered() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFileFillsOnlyTheListsNoReadAnswered") }

        var s = launched()
        let own = [M.a2]
        answer(&s, Playlist.libraryID, own)  // Albums answered before the file came in
        send(&s, .listsRemembered(Self.file))
        #expect(s.tracks(in: Playlist.libraryID) == own)  // the read's songs stay
        #expect(s.tracks(in: Playlist.allSongsID) == M.all.tracks)
        #expect(s.tracks(in: M.mix.id) == M.mix.tracks)
        #expect(s.library.map(\.id) == M.lists.map(\.id))  // the file's order
        #expect(s.playlistsLoaded && s.loadedTracks.isSuperset(of: [M.all.id, M.mix.id]))
        #expect(!s.loadedTracks.contains(M.unread.id))  // not read when the file was written
        #expect(s.listsFromFile == [M.all.id, M.mix.id, Self.playlistsKey])
        // No read time: each list counts as never read, so it reads again.
        #expect(s.readAt[M.all.id] == nil && s.readAt[M.mix.id] == nil && s.readAt[Self.playlistsKey] == nil)
    }

    @Test func theFileListsStillReadAtLaunch() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFileListsStillReadAtLaunch") }

        var s = launched()
        let fx = send(&s, .listsRemembered(Self.file))
        #expect(reads(fx) == [Playlist.libraryID, Playlist.allSongsID])  // as with no file
        #expect(s.listsFromFile.contains(Playlist.libraryID))
        answer(&s, Playlist.libraryID, M.albums.tracks)
        #expect(!s.listsFromFile.contains(Playlist.libraryID) && s.readAt[Playlist.libraryID] == 100)
        #expect(s.savedListsDropped == 0)  // the same account
    }

    @Test func theListsWaitForTheLoginCheck() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theListsWaitForTheLoginCheck") }

        var s = restoring()
        send(&s, .listsRemembered(Self.file))
        #expect(s.library.isEmpty && s.savedListsBox.value.pending != nil)
        send(&s, .restored(token: 1, ok: true))
        #expect(s.tracks(in: M.mix.id) == M.mix.tracks && s.savedListsBox.value.pending == nil)
    }

    @Test func noLoginShowsNoList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noLoginShowsNoList") }

        var s = restoring()
        send(&s, .listsRemembered(Self.file))
        send(&s, .restored(token: 1, ok: false))
        #expect(s.library.isEmpty && s.savedListsBox.value.pending == nil && s.listsFromFile.isEmpty)
    }

    @Test func coverFlowDoesNotWaitWhenItsListsCameFromTheFile() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowDoesNotWaitWhenItsListsCameFromTheFile") }

        var s = launched()
        send(&s, .listsRemembered(Self.file))
        #expect(s.artReads[Playlist.allSongsID] != nil)  // its read runs
        s.top.sel = s.rows(for: s.top).firstIndex(of: .coverFlow) ?? -1
        send(&s, .select, now: 1000)
        #expect(s.top.screen == .coverFlow && !s.top.loading && s.coverFlowHoldAt == nil)
        #expect(!s.coverFlowAlbums.isEmpty)
    }

    // MARK: - The first read replaces the file's list in place

    @Test func aSongListKeepsItsSelectedSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongListKeepsItsSelectedSong") }

        var s = launched()
        send(&s, .listsRemembered(Self.file))
        s.stack.append(Frame(screen: .tracks(playlist: M.mix.id)))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .track(M.a1.id)) ?? -1
        let newer = [M.c1, M.b1, M.a1]  // a song came in above
        answer(&s, M.mix.id, newer)
        #expect(s.tracks(in: M.mix.id) == newer)
        #expect(s.rows(for: s.top)[s.top.sel] == .track(M.a1.id))
        #expect(!s.listsFromFile.contains(M.mix.id) && s.readAt[M.mix.id] == 100)
    }

    @Test func aRefreshOfAFileListKeepsItsSelectedSongToo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRefreshOfAFileListKeepsItsSelectedSongToo") }

        var s = launched()
        send(&s, .listsRemembered(Self.file))
        s.stack.append(Frame(screen: .tracks(playlist: M.mix.id)))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .track(M.a1.id)) ?? -1
        s.refreshing.insert(M.mix.id)
        send(&s, .tracksRefreshed(playlist: M.mix.id, tracks: [M.c1, M.b1, M.a1]))
        #expect(s.rows(for: s.top)[s.top.sel] == .track(M.a1.id))
        #expect(!s.listsFromFile.contains(M.mix.id))
    }

    /// Codex on #1080: the file comes in while a playlist's own read (on screen) runs. Its answer
    /// is the list's first read: the file's copy ends, and the next write keeps the new songs.
    @Test func aForegroundReadThatEndsAfterTheFileReplacesTheFilesList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aForegroundReadThatEndsAfterTheFileReplacesTheFilesList") }

        var s = launched()
        s.library = [Playlist(id: M.mix.id, name: "Mix", tracks: [], trackCount: 2), M.unread]
        s.playlistsLoaded = true
        s.stack.append(Frame(screen: .playlists))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .playlist(M.mix.id)) ?? -1
        let fx = send(&s, .select)
        let token = fx.compactMap { if case .fetchTracks(let t, M.mix.id) = $0 { t } else { nil } }.first
        #expect(token != nil && s.top.loading)
        send(&s, .listsRemembered(Self.file))  // the file comes in while the read runs
        #expect(s.listsFromFile.contains(M.mix.id))
        let newer = [M.c1, M.b1, M.a1]
        send(&s, .tracksLoaded(token: token ?? -1, playlist: M.mix.id, tracks: newer))
        #expect(s.tracks(in: M.mix.id) == newer)
        #expect(!s.listsFromFile.contains(M.mix.id))
        let snap = s.savedListsSnapshot(keys: nil)
        #expect(snap.read.contains(M.mix.id))
        #expect(snap.build(old: Self.file).tracks(of: M.mix.id) == newer)
    }

    @Test func coverFlowKeepsItsMiddleAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowKeepsItsMiddleAlbum") }

        var s = launched()
        s.coverFlowShows = .albumsOnly
        send(&s, .listsRemembered(Self.file))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .coverFlow) ?? -1
        send(&s, .select, now: 1000)
        let b = s.coverFlowAlbums.firstIndex { $0.id == M.albumB.id } ?? -1
        s.top.sel = b; s.coverFlowAlbum = M.albumB.id  // turned to B
        #expect(s.coverFlowAlbums[s.top.sel].id == M.albumB.id)
        let first = Album(id: "applemusic:album:0", name: "0", artist: "x")
        answer(&s, Playlist.libraryID, [M.song("z1", "z", first)] + M.albums.tracks)  // an album came in first
        #expect(s.coverFlowAlbums.first?.id == first.id)
        #expect(s.coverFlowAlbums[s.top.sel].id == M.albumB.id)
    }

    @Test func thePlaylistListReplacesTheFilesAndPlaylistsThatLeftGo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlaylistListReplacesTheFilesAndPlaylistsThatLeftGo") }

        var s = launched()
        send(&s, .listsRemembered(Self.file))
        s.refreshing.insert(Self.playlistsKey)
        send(&s, .playlistsRefreshed([M.mix]))  // "Later" was deleted
        #expect(!s.library.contains { $0.id == M.unread.id })
        #expect(s.tracks(in: M.mix.id) == M.mix.tracks)  // its songs stay until its own read
        #expect(s.listsFromFile.contains(M.mix.id) && !s.listsFromFile.contains(Self.playlistsKey))
    }

    // MARK: - Another account

    @Test func anotherAccountsListsGoAtTheFirstLibraryRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anotherAccountsListsGoAtTheFirstLibraryRead") }

        var s = launched()
        send(&s, .listsRemembered(Self.file))
        let theirs = [Track(id: "o1", title: "o", artist: "o", duration: 1, album: M.albumA, number: 1)]
        answer(&s, Playlist.libraryID, theirs)
        #expect(s.savedListsDropped == 1 && s.listsFromFile.isEmpty)
        #expect(s.tracks(in: Playlist.libraryID) == theirs)
        #expect(s.tracks(in: M.mix.id).isEmpty && !s.library.contains { $0.id == M.mix.id || $0.id == M.unread.id })
        #expect(!s.loadedTracks.contains(Playlist.allSongsID) && !s.playlistsLoaded)
        #expect(s.refreshing.contains(Self.playlistsKey))  // the playlist list reads (again)
        // The All read that ran answers as with no file.
        answer(&s, Playlist.allSongsID, theirs)
        #expect(s.tracks(in: Playlist.allSongsID) == theirs && s.savedListsDropped == 1)
    }

    /// Codex on #1077: a refresh that finds another account removes file lists from `library`
    /// before its own list is written (no stale index).
    @Test func aRefreshThatFindsAnotherAccountWritesItsOwnList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRefreshThatFindsAnotherAccountWritesItsOwnList") }

        var s = launched()
        send(&s, .listsRemembered(Self.file))
        let theirs = [Track(id: "o1", title: "o", artist: "o", duration: 1)]
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: theirs))
        #expect(s.savedListsDropped == 1)
        #expect(s.tracks(in: Playlist.allSongsID) == theirs)
        #expect(!s.library.contains { $0.id == M.mix.id })
    }

    @Test func aSignOutForgetsTheFileListsAndKeepsTheDropCount() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSignOutForgetsTheFileListsAndKeepsTheDropCount") }

        var s = launched()
        send(&s, .listsRemembered(Self.file))
        answer(&s, Playlist.libraryID, [Track(id: "o1", title: "o", artist: "o", duration: 1)])
        send(&s, .listsRemembered(Self.file))  // a late copy shows again until its read
        #expect(!s.listsFromFile.isEmpty)
        send(&s, .accountChanged)
        #expect(s.listsFromFile.isEmpty && s.savedListsDropped == 1 && s.library.isEmpty)
    }

    /// Codex on #1078: the phone removes the file when the account session changes, also when
    /// the change and the new sign-in come between two beats (`offlineSession` grows).
    @Test func anAccountChangeStartsANewSession() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAccountChangeStartsANewSession") }

        var s = SavedListsStoreTests().launched()
        send(&s, .listsRemembered(Self.file))
        let before = s.offlineSession
        send(&s, .accountChanged)
        send(&s, .restored(token: s.authAttempt, ok: true))
        #expect(s.signedIn && s.offlineSession != before && s.listsFromFile.isEmpty)
    }

    // MARK: - The play log: counts only

    @MainActor @Test func thePlayLogSaysHowManyListsShowedWithNoNames() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlayLogSaysHowManyListsShowedWithNoNames") }

        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: launched(),
                          env: Dependencies(now: { 0 }, random: { _ in 0 }), platform: .phone)
        let log = PlayLog()
        log.start()
        store.playLog = log
        store.send(.listsRemembered(Self.file))
        #expect(log.text.contains("saved lists: 4 of 4 lists shown from the file, 4 songs"))
        store.send(.listsRemembered(Self.file))
        #expect(log.text.contains("saved lists: none used"))
        #expect(!log.text.contains("Mix") && !log.text.contains("t a1"))
    }
}

/// Saved lists, PR 3: the phone's wiring rules that test on Linux (same reads, the snapshot,
/// whole and part answers, the first list line, the two-step writes).
@Suite struct SavedListsPhoneTests {
    typealias M = SavedListsTests
    static let file = SavedListsStoreTests.file

    func launched() -> AppState { SavedListsStoreTests().launched() }

    /// The list each read effect reads ("playlists", "artists", or the list's ID).
    func readKeys(_ fx: [Effect]) -> [String] {
        fx.compactMap { e -> String? in
            switch e {
            case .readArtTracks(_, let id), .refreshTracks(let id), .fetchTracks(_, let id): id
            case .refreshPlaylists, .fetchPlaylists: "playlists"
            case .refreshArtists, .fetchArtists: "artists"
            default: nil
            }
        }
    }

    /// Answers every read in `fx` as the library would, until no read is left; the read keys.
    func answerAll(_ s: inout AppState, _ fx: [Effect]) -> [String] {
        var queue = fx, keys: [String] = []
        var n = 0
        while !queue.isEmpty && n < 50 {
            n += 1
            let e = queue.removeFirst()
            keys += readKeys([e])
            switch e {
            case .readArtTracks(let token, let id):
                queue += send(&s, .artTracksRead(token: token, playlist: id, tracks: M.lists.first { $0.id == id }?.tracks ?? []))
            case .refreshPlaylists:
                queue += send(&s, .playlistsRefreshed([M.mix, M.unread]))
            case .refreshArtists:
                queue += send(&s, .artistsRefreshed([]))
            case .refreshTracks(let id):
                queue += send(&s, .tracksRefreshed(playlist: id, tracks: M.lists.first { $0.id == id }?.tracks ?? []))
            case .fetchTracks(let token, let id):
                queue += send(&s, .tracksLoaded(token: token, playlist: id, tracks: M.lists.first { $0.id == id }?.tracks ?? []))
            default: break
            }
        }
        return keys
    }

    /// CTO on PR 3, point 2: a launch with the file starts the same reads as a launch with no
    /// file: Albums, All, the playlist list and the artists, and a playlist's songs when it opens.
    @Test func aLaunchWithTheFileStartsTheSameReads() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLaunchWithTheFileStartsTheSameReads") }

        func run(file: Bool) -> (launch: [String], open: [String], s: AppState) {
            var s = launched()
            var fx = file ? send(&s, .listsRemembered(Self.file)) : []
            fx += send(&s, .tick)
            let launch = answerAll(&s, fx)
            // Playlists, then the playlist Mix.
            s.top.sel = s.rows(for: s.top).firstIndex(of: .playlists) ?? -1
            var open = answerAll(&s, send(&s, .select))
            s.top.sel = s.rows(for: s.top).firstIndex(of: .playlist(M.mix.id)) ?? -1
            open += answerAll(&s, send(&s, .select))
            return (launch, open, s)
        }
        let none = run(file: false), withFile = run(file: true)
        #expect(Set(withFile.launch) == Set(none.launch))
        #expect(Set(none.launch).isSuperset(of: [Playlist.libraryID, Playlist.allSongsID, "playlists"]))
        #expect(none.open.contains(M.mix.id) && withFile.open.contains(M.mix.id))  // its songs read in both
        #expect(withFile.s.tracks(in: M.mix.id) == none.s.tracks(in: M.mix.id))
        #expect(withFile.s.listsFromFile.isEmpty)
    }

    // MARK: - Whole and part answers

    @Test func anAnswerWithNoNetworkIsPartAndTheNextWholeOneClearsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAnswerWithNoNetworkIsPartAndTheNextWholeOneClearsIt") }

        var s = launched()
        var offline = M.mix.tracks
        offline[0].coverID = nil; offline[0].largeCoverID = nil; offline[0].coverUnknown = true
        s.artTok += 1; s.artReads[M.mix.id] = s.artTok
        s.library.append(Playlist(id: M.mix.id, name: "Mix", tracks: []))
        send(&s, .artTracksRead(token: s.artTok, playlist: M.mix.id, tracks: offline))
        #expect(s.savedListsPartRead == [M.mix.id])
        s.refreshing.insert(M.mix.id)
        send(&s, .tracksRefreshed(playlist: M.mix.id, tracks: M.mix.tracks))
        #expect(s.savedListsPartRead.isEmpty)
        s.offline = true; s.refreshing.insert(M.mix.id)
        send(&s, .tracksRefreshed(playlist: M.mix.id, tracks: M.mix.tracks))
        #expect(s.savedListsPartRead == [M.mix.id])  // no network: not whole
    }

    // MARK: - The snapshot

    @Test func theSnapshotKeepsTheLibraryListsAndTheirReads() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSnapshotKeepsTheLibraryListsAndTheirReads") }

        var s = launched()
        send(&s, .listsRemembered(Self.file))
        let album = Playlist(id: M.albumA.id, name: "", tracks: [M.a1])  // kept hidden for a panel
        s.library.append(album); s.loadedTracks.insert(album.id)
        let snap = s.savedListsSnapshot(keys: ["p:1"])
        #expect(snap.lists.map(\.id) == M.lists.map(\.id))
        #expect(snap.read.isEmpty)  // the lists from the file were not answered in this launch
        // The build keeps the file's entries for them.
        let built = snap.build(old: Self.file)
        #expect(built.tracks(of: M.mix.id) == M.mix.tracks && built.accountKeys == ["p:1"])
        // With no old file they have no songs.
        #expect(snap.build(old: nil).readCount == 0)
    }

    @Test func theAccountKeysStayWhenTheWatchHasNone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAccountKeysStayWhenTheWatchHasNone") }

        let old = SavedLists.build(M.lists, read: M.read, keys: ["s:1", "s:2"])
        #expect(old.accountKeys == ["s:1", "s:2"])
        #expect(SavedLists.build(M.lists, read: M.read, old: old).accountKeys == ["s:1", "s:2"])
        #expect(SavedLists.build(M.lists, read: M.read, old: old, keys: []).accountKeys == ["s:1", "s:2"])
        #expect(SavedLists.build(M.lists, read: M.read, old: old, keys: ["s:3"]).accountKeys == ["s:3"])
        let many = Set((0..<300).map { "s:\($0)" })
        #expect(SavedLists.build(M.lists, read: M.read, keys: many).accountKeys?.count == SavedLists.keyCap)
        #expect(SavedLists.build(M.lists, read: M.read).accountKeys == nil)
    }

    /// CTO on PR 3, point 4: the main actor's part of a write is the snapshot (value copies).
    @Test(arguments: [775, 20_000]) func theSnapshotCost(songs: Int) {
        var s = launched()
        let lists = M().library(songs: songs, albums: songs / 10, playlists: 10)
        s.library = lists
        s.loadedTracks = Set(lists.map(\.id))
        for p in lists { s.readAt[p.id] = 100 }
        let started = ContinuousClock.now
        let snap = s.savedListsSnapshot(keys: nil)
        let ms = PlayLog.ms(since: started)
        let builtAt = ContinuousClock.now
        let built = snap.build(old: nil)
        let buildMs = PlayLog.ms(since: builtAt)
        #expect(built.songCount == songs)
        print("saved lists measure \(songs): snapshot on main \(ms) ms, build off main \(buildMs) ms")
        #expect(ms < 50)
    }

    // MARK: - Two-step writes

    @Test func aBuildFromBeforeASignOutIsDropped() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBuildFromBeforeASignOutIsDropped") }

        var writes = SavedListWrites()
        writes.launchRead(nil)
        let step = writes.step(signedIn: true, readAt: ["x": 1], now: 1000)
        guard case .build(generation: let generation) = step else { Issue.record("no build"); return }
        #expect(writes.step(signedIn: false, readAt: [:], now: 1001) == .remove(.signOut))
        #expect(writes.built(M.saved, generation: generation, now: 1002) == .none)
        // Signed in again: a new build is asked and written.
        guard case .build(generation: let next) = writes.step(signedIn: true, readAt: ["x": 2], now: 1003) else { Issue.record("no build"); return }
        #expect(next != generation)
        #expect(writes.built(M.saved, generation: next, now: 1003) == .write(M.saved))
    }

    @Test func aBuildDueWhileOneRunsComesAtTheNextLook() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBuildDueWhileOneRunsComesAtTheNextLook") }

        var writes = SavedListWrites()
        writes.launchRead(nil)
        guard case .build = writes.step(signedIn: true, readAt: ["x": 1], now: 1000) else { Issue.record("no build"); return }
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 1000) == .none)  // the same reads
        writes.buildLater()
        guard case .build = writes.step(signedIn: true, readAt: ["x": 1], now: 1001) else { Issue.record("no build"); return }
    }

    // MARK: - The play log

    @MainActor @Test func theFirstListLineSaysWhenAndFromWhere() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFirstListLineSaysWhenAndFromWhere") }

        let clock = CoverFlowFollowTests.Clock()
        clock.set(0)
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: launched(),
                          env: Dependencies(now: { clock.now }, random: { _ in 0 }), platform: .phone)
        let log = PlayLog()
        log.start()
        store.playLog = log
        store.send(.launch)  // signed in already: only the time is taken
        clock.set(0.25)
        store.send(.listsRemembered(Self.file))
        clock.set(0.5)
        store.send(.tick)
        #expect(log.text.contains("saved lists: first list ready 250 ms after launch, from the file"))
        #expect(log.text.components(separatedBy: "first list ready").count == 2)  // once
    }
}
