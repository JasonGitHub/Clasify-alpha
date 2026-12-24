import Testing
@testable import ClasifyCore

/// #1287 (Jason's build OK 15:24 JST 12-24): myPod is set up, but this iPhone was never asked
/// for Apple Music access (a new phone). The launch's restore never asks, so it fails
/// (`.restored` ok false) and the login screen is at the bottom of the stack. The open Duo shows
/// the first run's welcome look there ("Close your iPhone to set up."), held wide only.
@Suite struct DuoNeverAskedTests {
    @Test func neverAskedShowsTheWelcomeWideOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) neverAskedShowsTheWelcomeWideOnly") }

        let r = Self.neverAsked()
        #expect(r.onLogin, "the failed restore leaves Hello (#1289), not restoring, not signed in")
        #expect(r.look == .welcome, "never asked: innerLook \(r.look)")
        #expect(r.duo == .wideOnly, "never asked: Duo turning \(r.duo)")
        #expect(r.phone == .upright, "never asked: phone turning \(r.phone)")
    }

    /// The person presses the center on Hello (outer display): Apple's question shows over it,
    /// and the welcome stays. The folded Duo shows today's screen.
    @Test func theQuestionAndTheFoldKeepTheirLooks() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theQuestionAndTheFoldKeepTheirLooks") }

        #expect(Self.asking() == .welcome)
        #expect(Self.folded() == .today)
    }

    /// The same check after `.accountChanged` to an account this iPhone never asked about.
    @Test func neverAskedAfterAnAccountChangeShowsTheWelcome() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) neverAskedAfterAnAccountChangeShowsTheWelcome") }

        let r = Self.neverAskedAfterAccountChange()
        #expect(r.onLogin && r.look == .welcome && r.duo == .wideOnly && r.phone == .upright)
    }

    /// Refused access still shows Access Is Off; a phone that signs in is unchanged (albums).
    @Test func deniedAndSignedInAreUnchanged() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) deniedAndSignedInAreUnchanged") }

        let denied = Self.denied()
        #expect(denied.look == .accessOff && denied.duo == .wideOnly && denied.phone == .upright)
        let signedIn = Self.signedIn()
        #expect(signedIn.look == .loading && signedIn.duo == .wideOnly && signedIn.phone == .any)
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
        // #1289: the phone shows the first run's Hello again (setup not done until Music ends).
        return (s.stack == [Frame(screen: .hello)] && !s.signedIn && !s.restoring && !s.setupDone,
                s.innerLook,
                PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 669),
                PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 440))
    }

    @inline(never) static func values(_ s: AppState) -> Result {
        (s.stack.first?.screen == .hello && !s.signedIn && !s.restoring && !s.setupDone,
         s.innerLook,
         PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 669),
         PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 440))
    }

    @inline(never) static func launched() -> AppState {
        var s = InnerAlbumsTests.wide()
        s.signedIn = false; s.stack = [Frame(screen: .login)]
        s.library = []; s.loadedTracks = []
        send(&s, .launch)
        return s
    }

    @inline(never) static func asking() -> InnerLook {
        var s = launched()
        send(&s, .restored(token: s.authAttempt, ok: false))
        send(&s, .screenShape(.short))
        send(&s, .select)  // Hello: the login asks (#1289)
        send(&s, .screenShape(.wide))
        return s.innerLook
    }

    @inline(never) static func folded() -> InnerLook {
        var s = launched()
        send(&s, .restored(token: s.authAttempt, ok: false))
        send(&s, .screenShape(.short))
        return s.innerLook
    }

    @inline(never) static func neverAskedAfterAccountChange() -> Result {
        var s = InnerAlbumsTests.wide()
        send(&s, .accountChanged)
        send(&s, .restored(token: s.authAttempt, ok: false))
        return values(s)
    }

    @inline(never) static func denied() -> Result {
        var s = launched()
        send(&s, .accessDenied(token: s.authAttempt))
        return values(s)
    }

    @inline(never) static func signedIn() -> Result {
        var s = launched()
        send(&s, .restored(token: s.authAttempt, ok: true))
        return values(s)
    }
}
