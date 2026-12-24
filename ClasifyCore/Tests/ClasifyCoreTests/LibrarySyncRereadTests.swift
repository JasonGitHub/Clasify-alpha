import Testing

@testable import ClasifyCore

/// CLA-274: the iPhone reads the playlists again after a library change, at most once per 30 s,
/// and only when the check found the same account.
@Suite struct LibrarySyncRereadTests {
    @Test func onlyASettledLibraryChangeOfTheSameAccountRereads() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyASettledLibraryChangeOfTheSameAccountRereads") }

        let gate = LibrarySyncReread()
        #expect(gate.step(.same, libraryChanged: true, at: 100) == .now)
        #expect(gate.step(.same, libraryChanged: false, at: 100) == .none)  // the app came back, or a subscription update
        for other in [AccountCheck.first, .changed, .emptyNow, .emptyTwice, .unread] {
            #expect(gate.step(other, libraryChanged: true, at: 100) == .none, "\(other)")
        }
    }

    @Test func aChangeWaitsThroughAnEmptyOrFailedCheck() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aChangeWaitsThroughAnEmptyOrFailedCheck") }

        #expect(LibrarySyncReread.keepsChange(.emptyNow))
        #expect(LibrarySyncReread.keepsChange(.unread))
        for used in [AccountCheck.same, .first, .changed, .emptyTwice] {
            #expect(!LibrarySyncReread.keepsChange(used), "\(used)")
        }
    }

    @Test func atMostOnceIn30SecondsAndALaterChangeWaitsForTheGap() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) atMostOnceIn30SecondsAndALaterChangeWaitsForTheGap") }

        var gate = LibrarySyncReread()
        #expect(LibrarySyncReread.gap == 30)
        gate.ran(at: 100)
        #expect(gate.step(.same, libraryChanged: true, at: 110) == .after(20))  // not dropped: it waits
        #expect(gate.step(.same, libraryChanged: true, at: 129.5) == .after(0.5))
        #expect(gate.step(.same, libraryChanged: true, at: 130) == .now)
        gate.ran(at: 130)
        #expect(gate.lastAt == 130)
        gate.reset()
        #expect(gate.step(.same, libraryChanged: true, at: 131) == .now)
    }

    @Test func aPlaylistReadWithNoNameIsNotKept() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlaylistReadWithNoNameIsNotKept") }

        #expect(PlaylistReadCheck.keep(name: "Road Trip"))
        #expect(!PlaylistReadCheck.keep(name: ""))
        #expect(PlaylistReadCheck.keep(names: ["A", "B"]))
        #expect(!PlaylistReadCheck.keep(names: ["A", ""]))
        #expect(PlaylistReadCheck.keep(names: []))
    }

    @Test func theRereadDoesNotCutThePlayingSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRereadDoesNotCutThePlayingSong") }

        var s = playing(3)
        send(&s, .menu)  // back to the song list; the song plays on
        s.isPlaying = true
        let song = s.current
        #expect(song != nil)
        let effects = send(&s, .libraryStale, now: 200)
        #expect(effects == [.refreshTracks(playlist: "focus"), .refreshPlaylists])  // reads only: no play, no stop
        #expect(s.current == song)
        #expect(s.isPlaying)
    }

    /// Codex on #794: a read that ran when the library changed can bring the old lists. It is
    /// shown, but the list reads again once; a read that started after the change counts as fresh.
    @Test func aReadThatRanDuringTheChangeReadsAgainOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReadThatRanDuringTheChangeReadsAgainOnce") }

        var s = mainMenu()
        send(&s, openFocus(1))
        #expect(send(&s, .libraryStale, now: 101) == [.refreshTracks(playlist: "focus"), .refreshPlaylists])
        #expect(send(&s, .libraryStale, now: 102) == [])  // both reads run: not started twice
        // CLA-367: and the main menu's quiet cover read of Liked Songs, which runs too (it never ends here).
        #expect(s.artReads[Playlist.likedSongsID] != nil)
        #expect(s.staleReads == ["focus", AppState.readKey(.playlists), Playlist.likedSongsID])
        #expect(send(&s, .tracksRefreshed(playlist: "focus", tracks: focus.tracks), now: 103) == [.refreshTracks(playlist: "focus")])
        #expect(send(&s, .playlistsRefreshed([focusInfo]), now: 104) == [.refreshPlaylists])
        #expect(s.staleReads == [Playlist.likedSongsID])
        #expect(send(&s, .tracksRefreshed(playlist: "focus", tracks: focus.tracks), now: 105) == [])  // fresh now
        #expect(send(&s, .playlistsRefreshed([focusInfo]), now: 106) == [])
        #expect(s.readAt["focus"] == 105)
    }

    @Test func aFailedReadDuringTheChangeAlsoReadsAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedReadDuringTheChangeAlsoReadsAgain") }

        var s = mainMenu()
        send(&s, openFocus(1))
        send(&s, .libraryStale, now: 101)
        send(&s, .libraryStale, now: 102)
        #expect(send(&s, .tracksRefreshed(playlist: "focus", tracks: nil), now: 103) == [.refreshTracks(playlist: "focus")])
    }
}
