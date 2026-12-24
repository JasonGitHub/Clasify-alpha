import Testing
@testable import ClasifyCore

/// #1287 (Jason's build OK 15:24 JST 12-24): myPod is set up, but this iPhone was never asked
/// for Apple Music access (a new phone). The launch's restore never asks, so it fails
/// (`.restored` ok false) and the login screen is at the bottom of the stack. The open Duo shows
/// the first run's welcome look there ("Close your iPhone to set up."), held wide only.
@Suite struct DuoNeverAskedTests {
    @Test func neverAskedShowsTheWelcomeWideOnly() {
        let r = Self.neverAsked()
        #expect(r.onLogin, "the failed restore leaves the login screen, not restoring, not signed in")
        #expect(r.look == .welcome, "never asked: innerLook \(r.look)")
        #expect(r.duo == .wideOnly, "never asked: Duo turning \(r.duo)")
        #expect(r.phone == .upright, "never asked: phone turning \(r.phone)")
    }

    typealias Result = (onLogin: Bool, look: InnerLook, duo: PhoneTurns, phone: PhoneTurns)

    // Each state in its own frame (macOS test thread stack: SidewaysTests).

    /// A set-up phone starts, open: the main menu while the stored login is checked, then the
    /// check fails (never asked: `AppleMusicLibrary.restoreSession(asking: false)` is `.failed`).
    @inline(never) static func neverAsked() -> Result {
        var s = InnerAlbumsTests.wide()
        s.signedIn = false; s.stack = [Frame(screen: .login)]
        s.library = []; s.loadedTracks = []
        send(&s, .launch)
        send(&s, .restored(token: s.authAttempt, ok: false))
        return (s.stack == [Frame(screen: .login)] && !s.signedIn && !s.restoring && s.setupDone,
                s.innerLook,
                PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 669),
                PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 440))
    }
}
