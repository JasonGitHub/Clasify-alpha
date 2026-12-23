import Testing
@testable import ClasifyCore

/// Designer 2 (12-24, from reading): on the open Duo, set up, the stored login check at launch
/// (`.launch` puts the main menu on the stack, `signedIn` stays false until `.restored`) and the
/// check after `.accountChanged` leave `sidewaysAllowed` false. Then the inner display would draw
/// today's front screen, upright, until the check answers (it can wait on the network).
/// Wanted: the album screen's loading look, held wide only, as for a loading album list.
@Suite struct DuoLaunchCheckTests {
    @Test func theLaunchCheckShowsTheLoadingLookWideOnly() {
        let r = Self.launchCheck()
        #expect(r.checking, "the check runs: main menu, not signed in, restoring")
        #expect(r.look == .loading, "launch check: innerLook \(r.look)")
        #expect(r.duo == .wideOnly, "launch check: Duo turning \(r.duo)")
        #expect(r.phone == .upright, "launch check: phone turning \(r.phone)")
    }

    @Test func theAccountCheckShowsTheLoadingLookWideOnly() {
        let r = Self.accountCheck()
        #expect(r.checking, "the check runs: main menu, not signed in, restoring")
        #expect(r.look == .loading, "account check: innerLook \(r.look)")
        #expect(r.duo == .wideOnly, "account check: Duo turning \(r.duo)")
        #expect(r.phone == .upright, "account check: phone turning \(r.phone)")
    }

    typealias Result = (checking: Bool, look: InnerLook, duo: PhoneTurns, phone: PhoneTurns)

    // Each state in its own frame (macOS test thread stack: SidewaysTests).

    @inline(never) static func values(_ s: AppState) -> Result {
        (s.stack == [Frame(screen: .main)] && !s.signedIn && s.restoring,
         s.innerLook,
         PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 669),
         PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 440))
    }

    /// A set-up phone starts: the login screen until `.launch`, then the main menu while the
    /// stored login is checked (CLA-120).
    @inline(never) static func launchCheck() -> Result {
        var s = InnerAlbumsTests.wide()
        s.signedIn = false; s.stack = [Frame(screen: .login)]
        s.library = []; s.loadedTracks = []
        send(&s, .launch)
        return values(s)
    }

    /// iOS says the Apple Account changed: sign out, main menu, check the new login.
    @inline(never) static func accountCheck() -> Result {
        var s = InnerAlbumsTests.wide()
        send(&s, .accountChanged)
        return values(s)
    }
}
