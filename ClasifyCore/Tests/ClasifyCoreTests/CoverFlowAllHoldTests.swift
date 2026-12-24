import Testing
@testable import ClasifyCore

/// CLA-335 fix (Jason "Ok" 12-15, D + A): (D) the phone starts the All list read at launch,
/// together with Albums; (A) a Cover Flow open before that read is in holds its loading look
/// until the All list is in, at most `coverFlowAllHoldLimit` (3 s), then shows its covers once.
extension ReadAheadTests {
    func allReads(_ fx: [Effect]) -> Int {
        fx.filter { if case .readArtTracks(_, Playlist.allSongsID) = $0 { true } else { false } }.count
    }

    // MARK: D: the All list reads at launch

    @Test func theAllListReadsAtLaunchTogetherWithAlbumsOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAllListReadsAtLaunchTogetherWithAlbumsOnce") }

        for shows in [CoverFlowShows.all, .albumsOnly] {
            var s = launched()
            s.coverFlowShows = shows
            #expect(s.albumsHaveAll)
            let start = send(&s, .tick)
            #expect(quietRead(start) == Playlist.libraryID && allReads(start) == 1)
            #expect(s.artReads[Playlist.allSongsID] != nil)
            #expect(allReads(send(&s, .tick)) == 0)  // once
            // Albums in: the read-ahead waits for the All list, then goes on with its other lists.
            #expect(allReads(send(&s, .artTracksRead(token: s.artReads[Playlist.libraryID] ?? -1,
                                                      playlist: Playlist.libraryID, tracks: Self.songs))) == 0)
            if shows == .all { send(&s, .playlistsRefreshed([Self.playlist])) }
            let next = send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1,
                                               playlist: Playlist.allSongsID, tracks: Self.songs))
            #expect(allReads(next) == 0 && s.loadedTracks.contains(Playlist.allSongsID))
            #expect(quietRead(next) == (shows == .all ? AppState.artistsKey : AppState.readKey(.playlists)))
        }
    }

    @Test func theAllListDoesNotReadAtLaunchWhenSignedOutNotSetUpOrLibraryOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAllListDoesNotReadAtLaunchWhenSignedOutNotSetUpOrLibraryOnly") }

        var s = launched(); s.signedIn = false
        #expect(allReads(send(&s, .tick)) == 0)
        s = launched(); s.setupDone = false
        #expect(allReads(send(&s, .tick)) == 0)
        s = launched(); s.songsScope = .libraryOnly
        #expect(!s.albumsHaveAll && allReads(send(&s, .tick)) == 0)
        s = launched(.mac)
        #expect(allReads(send(&s, .tick)) == 0)
    }

    /// A failed All read at launch is not tried again by the read-ahead (as any failed list).
    @Test func aFailedAllReadAtLaunchIsNotTriedAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedAllReadAtLaunchIsNotTriedAgain") }

        var s = launched()
        s.coverFlowShows = .albumsOnly
        send(&s, .tick)
        send(&s, .artTracksRead(token: s.artReads[Playlist.libraryID] ?? -1, playlist: Playlist.libraryID, tracks: Self.songs))
        let after = send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID, tracks: nil))
        #expect(allReads(after) == 0 && quietRead(after) == AppState.readKey(.playlists))
        #expect(s.readAheadBox.value.skipped.contains(Playlist.allSongsID))
    }

    // MARK: A: Cover Flow waits for the All list

    /// The library's albums and the playlist list are read; the All list read runs.
    func allRunning() -> AppState {
        var s = albumsRead(allRead: false)
        s.playlistsLoaded = true; s.readAt[AppState.readKey(.playlists)] = 999
        s.artTok += 1; s.artReads[Playlist.allSongsID] = s.artTok
        return s
    }

    @Test func coverFlowWaitsForTheAllListThenShowsItsCoversOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowWaitsForTheAllListThenShowsItsCoversOnce") }

        var s = allRunning()
        openCoverFlow(&s)
        #expect(s.top.screen == .coverFlow && s.top.loading && s.coverFlowHoldAt == 1000)
        #expect(!s.tickDue(at: 1002.9) && s.tickDue(at: 1003))
        send(&s, .tick, now: 1002)
        #expect(s.top.loading)  // past the playlist list's 1.5 s: still waits for the All list
        send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID,
                                tracks: Self.albumSongs), now: 1002.4)
        #expect(!s.top.loading && s.coverFlowHoldAt == nil)
    }

    @Test func aFailedAllReadOpensCoverFlowAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedAllReadOpensCoverFlowAtOnce") }

        var s = allRunning()
        openCoverFlow(&s)
        send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID, tracks: nil), now: 1000.4)
        #expect(s.top.screen == .coverFlow && !s.top.loading && !s.top.error && s.coverFlowHoldAt == nil)
    }

    /// No answer: Cover Flow shows its albums at 3 s. The All list that comes later still joins
    /// (the named case: the side covers can change then), with the middle album kept.
    @Test func coverFlowWaitsForTheAllListNoLongerThanThreeSeconds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowWaitsForTheAllListNoLongerThanThreeSeconds") }

        var s = allRunning()
        openCoverFlow(&s)
        send(&s, .tick, now: 1003)
        #expect(!s.top.loading && s.coverFlowHoldAt == nil)
        let middle = s.coverFlowAlbums[s.top.sel].id
        send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID,
                                tracks: Self.albumSongs), now: 1004)
        #expect(s.coverFlowAlbums[s.top.sel].id == middle)
    }

    /// Both waits: the playlist list comes first; the open still waits for the All list.
    @Test func coverFlowWaitsForThePlaylistListAndTheAllList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowWaitsForThePlaylistListAndTheAllList") }

        var s = albumsRead(allRead: false)
        s.artTok += 1; s.artReads[Playlist.allSongsID] = s.artTok
        openCoverFlow(&s)
        #expect(s.top.loading && s.coverFlowHoldAt == 1000)
        send(&s, .playlistsRefreshed([Self.playlist]), now: 1000.5)
        #expect(s.top.loading)
        send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID,
                                tracks: Self.albumSongs), now: 1001)
        #expect(!s.top.loading && s.coverFlowAlbums.map(\.name) == ["P", "Parcels"])
    }

    /// The All list read before: a reread does not hold the open (as the playlist list's reread).
    @Test func coverFlowDoesNotWaitForARereadOfTheAllList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowDoesNotWaitForARereadOfTheAllList") }

        var s = albumsRead()
        s.playlistsLoaded = true; s.readAt[AppState.readKey(.playlists)] = 9_999  // the All list: read at 100
        openCoverFlow(&s, now: 10_000)
        #expect(s.top.screen == .coverFlow && !s.top.loading && s.coverFlowHoldAt == nil)
    }

    /// CTO on #898: one wait per All read. A slow read (7-10 s) holds the first open 3 s only;
    /// an open again while the same read still runs shows at once, and the list joins later.
    @Test func coverFlowWaitsForTheAllListOncePerRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowWaitsForTheAllListOncePerRead") }

        var s = allRunning()
        openCoverFlow(&s)
        send(&s, .tick, now: 1003)
        #expect(!s.top.loading)
        send(&s, .menu, now: 1004)
        #expect(s.top.screen == .main)
        openCoverFlow(&s, now: 1005)
        #expect(s.top.screen == .coverFlow && !s.top.loading && s.coverFlowHoldAt == nil)
    }

    @Test func menuWhileCoverFlowWaitsForTheAllListEndsTheWait() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) menuWhileCoverFlowWaitsForTheAllListEndsTheWait") }

        var s = allRunning()
        openCoverFlow(&s)
        send(&s, .menu, now: 1000.2)
        send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID,
                                tracks: Self.albumSongs), now: 1000.5)
        #expect(s.top.screen == .main && s.coverFlowHoldAt == nil)
    }
}
