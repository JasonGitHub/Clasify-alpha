import Testing
@testable import ClasifyCore

/// CLA-398 (P1, a tester on build 161): "Cover Flow just seems to remain blank and won't move".
/// Proof only, no fix: a Cover Flow open that holds its loading look (CLA-247, CLA-335) gets a
/// token with no read of its own. When another screen is on top as the hold ends,
/// `endCoverFlowHold` clears the hold but leaves that frame loading, and no read can end it.
extension ReadAheadTests {
    @Test func nowPlayingOverAHoldingCoverFlowLeavesNoLoadingLookBehind() {
        var s = albumsRead()
        s.resumeWaiting = ResumeSpot(service: .appleMusic, list: "focus", track: "f2", t: 20)
        openCoverFlow(&s)  // the playlist list was never read: the open holds
        #expect(s.top.screen == .coverFlow && s.top.loading && s.coverFlowHoldAt == 1000)
        #expect(s.resumeBox.value.reading)  // the last run's song is read
        send(&s, .play, now: 1000.3)  // Play while it is on its way (CLA-338)
        #expect(s.resumeBox.value.playOnRestore)
        let focus = [Track(id: "f2", title: "f2", artist: "a", duration: 30)]
        send(&s, .resumeRead(list: "focus", track: "f2", tracks: focus), now: 1000.6)
        #expect(s.top.screen == .now)  // Now Playing opens over the holding Cover Flow
        send(&s, .tick, now: 1002)  // the hold's 1.5 s are over, with Now Playing on top
        #expect(s.coverFlowHoldAt == nil)
        send(&s, .menu, now: 1003)  // back to Cover Flow
        #expect(s.top.screen == .coverFlow)
        send(&s, .tick, now: 1030)
        let stuck = s.top.loading
        #expect(!stuck, "Cover Flow keeps its loading look with no read to end it")
    }
}
