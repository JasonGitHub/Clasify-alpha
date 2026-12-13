import Testing

@testable import ClasifyCore

/// CLA-274: the iPhone reads the playlists again after a library change, at most once per 30 s,
/// and only when the check found the same account.
@Suite struct LibrarySyncRereadTests {
    @Test func onlyASettledLibraryChangeOfTheSameAccountRereads() {
        let gate = LibrarySyncReread()
        #expect(gate.step(.same, libraryChanged: true, at: 100) == .now)
        #expect(gate.step(.same, libraryChanged: false, at: 100) == .none)  // the app came back, or a subscription update
        for other in [AccountCheck.first, .changed, .emptyNow, .emptyTwice, .unread] {
            #expect(gate.step(other, libraryChanged: true, at: 100) == .none, "\(other)")
        }
    }

    @Test func aChangeWaitsThroughAnEmptyOrFailedCheck() {
        #expect(LibrarySyncReread.keepsChange(.emptyNow))
        #expect(LibrarySyncReread.keepsChange(.unread))
        for used in [AccountCheck.same, .first, .changed, .emptyTwice] {
            #expect(!LibrarySyncReread.keepsChange(used), "\(used)")
        }
    }

    @Test func atMostOnceIn30SecondsAndALaterChangeWaitsForTheGap() {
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
        #expect(PlaylistReadCheck.keep(name: "Road Trip"))
        #expect(!PlaylistReadCheck.keep(name: ""))
        #expect(PlaylistReadCheck.keep(names: ["A", "B"]))
        #expect(!PlaylistReadCheck.keep(names: ["A", ""]))
        #expect(PlaylistReadCheck.keep(names: []))
    }

    @Test func theRereadDoesNotCutThePlayingSong() {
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
}
