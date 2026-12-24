import Testing
@testable import ClasifyCore

/// CLA-398 (P1, a tester on build 161): "Cover Flow just seems to remain blank and won't move".
/// A Cover Flow open that holds its loading look (CLA-247, CLA-335) gets a token with no read of
/// its own. When another screen opened over it, the hold's end must still end that frame's load,
/// and its albums read must still end it, so MENU never comes back to a loading look that stays.
/// The tester's path is not proven by a log.
extension ReadAheadTests {
    static let resumeSpot = ResumeSpot(service: .appleMusic, list: "focus", track: "f2", t: 20)
    static let focusSongs = [Track(id: "f2", title: "f2", artist: "a", duration: 30)]

    /// The Cover Flow frame, wherever it is in the stack.
    func flow(_ s: AppState) -> Frame? { s.stack.last { $0.screen == .coverFlow } }

    /// MENU until Cover Flow is on top (at most 4 times).
    func backToCoverFlow(_ s: inout AppState, now: Double) {
        for _ in 0..<4 where s.top.screen != .coverFlow && s.stack.count > 1 { send(&s, .menu, now: now) }
    }

    /// Play while the last run's song is on its way, then its answer: Now Playing opens over Cover Flow.
    func resumeOver(_ s: inout AppState, at t: Double) {
        send(&s, .play, now: t)
        #expect(s.resumeBox.value.playOnRestore)
        send(&s, .resumeRead(list: "focus", track: "f2", tracks: Self.focusSongs), now: t + 0.3)
        #expect(s.top.screen == .now)
    }

    @Test func nowPlayingOverAHoldingCoverFlowLeavesNoLoadingLookBehind() {
        var s = albumsRead()
        s.resumeWaiting = Self.resumeSpot
        openCoverFlow(&s)  // the playlist list was never read: the open holds
        #expect(s.top.screen == .coverFlow && s.top.loading && s.coverFlowHoldAt == 1000)
        #expect(s.resumeBox.value.reading)  // the last run's song is read
        resumeOver(&s, at: 1000.3)
        send(&s, .tick, now: 1002)  // the hold's 1.5 s are over, with Now Playing on top
        #expect(s.coverFlowHoldAt == nil)
        send(&s, .menu, now: 1003)  // back to Cover Flow
        #expect(s.top.screen == .coverFlow)
        send(&s, .tick, now: 1030)
        let stuck = s.top.loading
        #expect(!stuck, "Cover Flow keeps its loading look with no read to end it")
    }

    @Test func thePlaylistListArrivingUnderNowPlayingEndsTheHold() {
        var s = albumsRead()
        s.resumeWaiting = Self.resumeSpot
        openCoverFlow(&s)
        resumeOver(&s, at: 1000.2)
        send(&s, .playlistsRefreshed([Self.playlist]), now: 1001)
        #expect(s.top.screen == .now && s.coverFlowHoldAt == nil && flow(s)?.loading == false)
        send(&s, .menu, now: 1001.5)
        #expect(s.top.screen == .coverFlow && !s.top.loading && !s.top.error)
    }

    /// The albums were not read either: the open's own read runs. Its answer, with Now Playing
    /// on top, still fills the albums, while the hold runs and after it ended.
    @Test func theAlbumsReadUnderNowPlayingEndsTheLoadDuringAndAfterTheHold() {
        for answerFirst in [true, false] {
            var s = launched()
            s.resumeWaiting = Self.resumeSpot
            openCoverFlow(&s)
            let token = s.top.token
            #expect(s.top.loading && s.coverFlowHoldAt == 1000 && !s.isLoaded(.coverFlow))
            resumeOver(&s, at: 1000.2)
            let answer = Action.tracksLoaded(token: token, playlist: s.albumsList, tracks: Self.albumSongs)
            if answerFirst { send(&s, answer, now: 1001) }
            send(&s, .tick, now: 1003.1)  // the hold (3 s: the All list is not read either) ends, Now Playing on top
            #expect(s.coverFlowHoldAt == nil)
            if !answerFirst { send(&s, answer, now: 1003.5) }
            #expect(s.isLoaded(.coverFlow) && flow(s)?.loading == false, "answer first: \(answerFirst)")
            backToCoverFlow(&s, now: 1004)
            #expect(s.top.screen == .coverFlow && !s.top.loading && !s.top.error)
        }
    }

    /// A failed albums read under Now Playing shows the error look there (Center tries again).
    @Test func aFailedAlbumsReadUnderNowPlayingShowsTheErrorLook() {
        var s = launched()
        s.resumeWaiting = Self.resumeSpot
        openCoverFlow(&s)
        let token = s.top.token
        resumeOver(&s, at: 1000.2)
        send(&s, .tick, now: 1003.1)
        send(&s, .tracksLoaded(token: token, playlist: s.albumsList, tracks: nil), now: 1003.5)
        #expect(flow(s)?.loading == false && flow(s)?.error == true)
    }

    /// Every other way over or away from a holding Cover Flow ends with Cover Flow shown, not loading.
    @Test func otherWaysOverAHoldingCoverFlowEndWithItsCovers() {
        let ways: [(String, [Action])] = [
            ("shuffle songs: Play with nothing to resume", [.play]),
            ("the lock card's play", [.transport(.playPause)]),
            ("MENU and back", [.menu]),
        ]
        for (name, actions) in ways {
            var s = albumsRead()
            openCoverFlow(&s)
            for a in actions { send(&s, a, now: 1000.3) }
            send(&s, .tick, now: 1002)
            if flow(s) == nil { openCoverFlow(&s, now: 1003); send(&s, .tick, now: 1005) }
            backToCoverFlow(&s, now: 1006)
            send(&s, .tick, now: 1030)
            #expect(s.top.screen == .coverFlow && !s.top.loading, "\(name)")
        }
    }
}
