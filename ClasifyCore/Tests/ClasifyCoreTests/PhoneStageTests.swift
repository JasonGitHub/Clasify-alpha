import Testing
@testable import ClasifyCore

/// Debt clean-up A: one stage (`AppState.phoneStage`) behind `innerLook`, `sidewaysAllowed` and
/// `innerHoldsWide`. Each stage, from one wide open Duo, with the three answers the old separate
/// checks gave. Written before the move; it passes before and after it.
@Suite struct PhoneStageTests {
    struct Answers: Equatable { var look: InnerLook, sideways: Bool, holdsWide: Bool }

    @inline(never) static func answers(_ change: (inout AppState) -> Void) -> Answers {
        var s = InnerAlbumsTests.wide()
        change(&s)
        return Answers(look: s.innerLook, sideways: s.sidewaysAllowed, holdsWide: s.innerHoldsWide)
    }

    @Test func readyShowsTheAlbumScreenAndTurns() {
        let a = Self.answers { _ in }
        #expect(a.sideways && !a.holdsWide && a.look != .today, "\(a)")
    }

    @Test func notSetUpIsTheWelcomeHeldWide() {
        #expect(Self.answers { $0.setupDone = false } == Answers(look: .welcome, sideways: false, holdsWide: true))
    }

    @Test func neverAskedIsTheWelcomeHeldWide() {
        let a = Self.answers { $0.signedIn = false; $0.restoring = false; $0.stack = [Frame(screen: .login)] }
        #expect(a == Answers(look: .welcome, sideways: false, holdsWide: true))
    }

    @Test func accessOffIsItsOwnLookHeldWide() {
        let a = Self.answers { $0.signedIn = false; $0.stack = [Frame(screen: .accessOff)] }
        #expect(a == Answers(look: .accessOff, sideways: false, holdsWide: true))
    }

    @Test func theLoginCheckIsTheLoadingLookHeldWide() {
        let a = Self.answers { $0.signedIn = false; $0.restoring = true }
        #expect(a == Answers(look: .loading, sideways: false, holdsWide: true))
    }

    @Test func aHidingScreenKeepsTodaysScreenUpright() {
        for screen in [Screen.pay, .betaEnded, .noSongs] {
            let a = Self.answers { $0.stack.append(Frame(screen: screen)) }
            #expect(a == Answers(look: .today, sideways: false, holdsWide: false), "\(screen)")
        }
        // The login check with a hiding screen on top is not the check's look either.
        let c = Self.answers { $0.signedIn = false; $0.restoring = true; $0.stack.append(Frame(screen: .pay)) }
        #expect(c == Answers(look: .today, sideways: false, holdsWide: false))
    }

    @Test func spotifyKeepsTodaysScreenUpright() {
        #expect(Self.answers { $0.service = .spotify } == Answers(look: .today, sideways: false, holdsWide: false))
    }

    @Test func theMacHasNoInnerDisplay() {
        let a = Self.answers { $0.platform = .mac }
        #expect(a == Answers(look: .today, sideways: false, holdsWide: false))
        let b = Self.answers { $0.platform = .mac; $0.setupDone = false }
        #expect(b == Answers(look: .today, sideways: false, holdsWide: false))
    }
}
