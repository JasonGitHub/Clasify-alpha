import Testing
@testable import ClasifyCore

/// CLA-398 (P1, study only): a tester's Cover Flow showed its loading look (empty covers and
/// name shapes) with no end, on Wi-Fi. With the network path satisfied, no timer ends a Cover
/// Flow load: the only end is the read's answer (`PhoneOffline` limits a load to
/// `loadLimit` only while the path is not satisfied). These tests fail today. They use
/// `loadLimit` (10 s) as the bound only as a proposal: the end look is the CTO's and Jason's call.
extension ReadAheadTests {
    /// Way 1: the library read never answers (a MusicKit request that does not return). The
    /// network is up.
    @Test func aCoverFlowOpenWhoseReadNeverAnswersEndsItsLoadingLook() {
        var s = launched()
        send(&s, .networkPath(satisfied: true), now: 900)
        let fx = openCoverFlow(&s)
        #expect(s.top.screen == .coverFlow && s.top.loading)
        #expect(fx.contains { if case .fetchTracks(_, Playlist.libraryID) = $0 { true } else { false } })
        let end = 1000 + AppState.loadLimit
        #expect(s.tickDue(at: end))  // today: no timer is due, so the phone sends no tick
        send(&s, .tick, now: end)
        #expect(!s.top.loading)  // today: still loading, with no end
    }

    /// Way 2: the stored login check never answers (`.restored` never comes). Cover Flow opened
    /// from the main menu during the check starts no read (`fetch` waits for `.restored`).
    @Test func aCoverFlowOpenDuringALoginCheckThatNeverAnswersEndsItsLoadingLook() {
        var s = launched()
        s.signedIn = false; s.restoring = true
        send(&s, .networkPath(satisfied: true), now: 900)
        let fx = openCoverFlow(&s)
        #expect(s.top.screen == .coverFlow && s.top.loading)
        #expect(!fx.contains { if case .fetchTracks = $0 { true } else { false } })  // no read yet
        let end = 1000 + AppState.loadLimit
        #expect(s.tickDue(at: end))
        send(&s, .tick, now: end)
        #expect(!s.top.loading)  // today: still loading, with no end
    }
}
