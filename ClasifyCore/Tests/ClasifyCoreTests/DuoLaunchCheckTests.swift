import Testing
@testable import ClasifyCore

/// #1278 (Designer 2, 12-24): on the open Duo, set up, the stored login check at launch
/// (`.launch` puts the main menu on the stack, `signedIn` stays false until `.restored`) and the
/// check after `.accountChanged` left `sidewaysAllowed` false: the inner display drew today's
/// front screen, upright, until the check answered (it can wait on the network). Now: the album
/// screen's loading look, held wide only, with no bar, no read and no song action until the
/// check signs in. A phone stays upright; the folded Duo keeps today's screen.
@Suite struct DuoLaunchCheckTests {
    @Test func theLaunchCheckShowsTheLoadingLookWideOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLaunchCheckShowsTheLoadingLookWideOnly") }

        let r = Self.launchCheck()
        #expect(r.checking, "the check runs: main menu, not signed in, restoring")
        #expect(r.look == .loading, "launch check: innerLook \(r.look)")
        #expect(r.duo == .wideOnly, "launch check: Duo turning \(r.duo)")
        #expect(r.phone == .upright, "launch check: phone turning \(r.phone)")
        #expect(!r.reads, "nothing reads while signed out")
    }

    @Test func theAccountCheckShowsTheLoadingLookWideOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAccountCheckShowsTheLoadingLookWideOnly") }

        let r = Self.accountCheck()
        #expect(r.checking, "the check runs: main menu, not signed in, restoring")
        #expect(r.look == .loading, "account check: innerLook \(r.look)")
        #expect(r.duo == .wideOnly, "account check: Duo turning \(r.duo)")
        #expect(r.phone == .upright, "account check: phone turning \(r.phone)")
        #expect(!r.reads, "nothing reads while signed out")
    }

    /// The loading look of the check draws no bar (also with last run's paused song) and takes
    /// no song action: nothing plays, nothing reads, the look stays.
    @Test func theCheckDrawsNoBarAndTakesNoSongAction() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCheckDrawsNoBarAndTakesNoSongAction") }

        #expect(Self.checkBar() == nil)
        let actions: [Action] = [.barPlay, .barSongTap, .songTap(row: 0), .flowTap(index: 0), .flowDrag(travel: 2),
                                 .flowLift(velocity: 5), .albumClose, .select, .play, .openMusicApp, .openSettings]
        for action in actions { #expect(Self.checkIgnores(action), "\(action)") }
    }

    /// The check signs in: the albums list reads now (the built loading path), wide only.
    @Test func theCheckSignsInAndTheAlbumsRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCheckSignsInAndTheAlbumsRead") }

        let r = Self.signedInAfterCheck()
        #expect(r.look == .loading && r.duo == .wideOnly && r.reads)
    }

    @Test func folded_theCheckKeepsTodaysScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) folded_theCheckKeepsTodaysScreen") }

        #expect(Self.foldedCheck() == .today)
    }

    typealias Result = (checking: Bool, look: InnerLook, duo: PhoneTurns, phone: PhoneTurns, reads: Bool)

    /// An effect that reads the library or plays.
    static func reads(_ fx: [Effect]) -> Bool {
        fx.contains { effect in
            switch effect {
            case .fetchPlaylists, .fetchTracks, .fetchArtists, .refreshPlaylists, .refreshTracks, .refreshArtists,
                .readArtTracks, .prefetch, .load: true
            default: false
            }
        }
    }

    // Each state in its own frame (macOS test thread stack: SidewaysTests).

    @inline(never) static func values(_ s: AppState, _ fx: [Effect]) -> Result {
        (s.stack == [Frame(screen: .main)] && !s.signedIn && s.restoring,
         s.innerLook,
         PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 669),
         PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 440),
         reads(fx) || s.inner.load != nil)
    }

    /// A set-up phone starts: the login screen until `.launch`, then the main menu while the
    /// stored login is checked (CLA-120). Last run's song is kept, paused (CLA-331).
    @inline(never) static func launched() -> (AppState, [Effect]) {
        var s = InnerAlbumsTests.wide()
        s.signedIn = false; s.stack = [Frame(screen: .login)]
        s.library = []; s.loadedTracks = []
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t0")
        let fx = send(&s, .launch)
        return (s, fx)
    }

    @inline(never) static func launchCheck() -> Result {
        let (s, fx) = launched()
        return values(s, fx)
    }

    /// iOS says the Apple Account changed: sign out, main menu, check the new login.
    @inline(never) static func accountCheck() -> Result {
        var s = InnerAlbumsTests.wide()
        let fx = send(&s, .accountChanged)
        return values(s, fx)
    }

    @inline(never) static func checkBar() -> TrackRef? {
        launched().0.innerBar
    }

    @inline(never) static func checkIgnores(_ action: Action) -> Bool {
        var s = launched().0
        let current = s.current, stack = s.stack
        let fx = send(&s, action)
        return !reads(fx) && s.inner.load == nil && s.current == current && s.stack == stack
            && s.innerLook == .loading && s.innerBar == nil
    }

    @inline(never) static func signedInAfterCheck() -> Result {
        var s = launched().0
        let fx = send(&s, .restored(token: s.authAttempt, ok: true))
        let r = values(s, fx)
        return (r.checking, r.look, r.duo, r.phone, r.reads)
    }

    @inline(never) static func foldedCheck() -> InnerLook {
        var s = launched().0
        send(&s, .screenShape(.short))
        return s.innerLook
    }
}
