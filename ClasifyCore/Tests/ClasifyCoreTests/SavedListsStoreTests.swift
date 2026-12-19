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

    @Test func onlyThePhoneKeepsItsLists() {
        #expect(Features(.phone).savedLists)
        #expect(!Features(.mac).savedLists && !Features(.macStore).savedLists)
        var s = launched(.mac)
        send(&s, .listsRemembered(Self.file))
        #expect(s.library.isEmpty && !s.playlistsLoaded && s.listsFromFile.isEmpty)
    }

    @Test func theFileIsNotUserInput() {
        #expect(!Action.listsRemembered(Self.file).isUserInput)
    }

    // MARK: - Launch

    @Test func theFileFillsOnlyTheListsNoReadAnswered() {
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
        var s = launched()
        let fx = send(&s, .listsRemembered(Self.file))
        #expect(reads(fx) == [Playlist.libraryID, Playlist.allSongsID])  // as with no file
        #expect(s.listsFromFile.contains(Playlist.libraryID))
        answer(&s, Playlist.libraryID, M.albums.tracks)
        #expect(!s.listsFromFile.contains(Playlist.libraryID) && s.readAt[Playlist.libraryID] == 100)
        #expect(s.savedListsDropped == 0)  // the same account
    }

    @Test func theListsWaitForTheLoginCheck() {
        var s = restoring()
        send(&s, .listsRemembered(Self.file))
        #expect(s.library.isEmpty && s.savedListsBox.value.pending != nil)
        send(&s, .restored(token: 1, ok: true))
        #expect(s.tracks(in: M.mix.id) == M.mix.tracks && s.savedListsBox.value.pending == nil)
    }

    @Test func noLoginShowsNoList() {
        var s = restoring()
        send(&s, .listsRemembered(Self.file))
        send(&s, .restored(token: 1, ok: false))
        #expect(s.library.isEmpty && s.savedListsBox.value.pending == nil && s.listsFromFile.isEmpty)
    }

    @Test func coverFlowDoesNotWaitWhenItsListsCameFromTheFile() {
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
        var s = launched()
        send(&s, .listsRemembered(Self.file))
        s.stack.append(Frame(screen: .tracks(playlist: M.mix.id)))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .track(M.a1.id)) ?? -1
        s.refreshing.insert(M.mix.id)
        send(&s, .tracksRefreshed(playlist: M.mix.id, tracks: [M.c1, M.b1, M.a1]))
        #expect(s.rows(for: s.top)[s.top.sel] == .track(M.a1.id))
        #expect(!s.listsFromFile.contains(M.mix.id))
    }

    @Test func coverFlowKeepsItsMiddleAlbum() {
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
        var s = launched()
        send(&s, .listsRemembered(Self.file))
        answer(&s, Playlist.libraryID, [Track(id: "o1", title: "o", artist: "o", duration: 1)])
        send(&s, .listsRemembered(Self.file))  // a late copy shows again until its read
        #expect(!s.listsFromFile.isEmpty)
        send(&s, .accountChanged)
        #expect(s.listsFromFile.isEmpty && s.savedListsDropped == 1 && s.library.isEmpty)
    }

    // MARK: - The play log: counts only

    @MainActor @Test func thePlayLogSaysHowManyListsShowedWithNoNames() {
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
