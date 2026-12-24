import Testing
@testable import ClasifyCore

/// #1267 reopened (Jason's hand run, Duo Simulator, iOS 27.3, 18:12:49-55): on the inner display
/// (669 pt) the mask asks wide only (`sideways: wide only, mask landscape`), but iOS still gives
/// the window 669 x 951 pt. The app then sends `tall` and draws the upright player, not the album
/// screen. Red until the open Duo shows the album screen in that window too.
@Suite struct DuoTallInnerWindowTests {
    /// The log's numbers: display 669 pt, the mask wide only, the window tall.
    @Test func theOpenDuoShowsTheAlbumsInATallInnerWindow() {
        let r = Self.tallInnerWindow()
        #expect(r.turns == .wideOnly, "the rule asks wide only, as the log says")
        #expect(r.look == .albums, "the open Duo shows the album screen (log: shape tall sent, upright player)")
    }

    // Each state in its own frame (macOS test thread stack: SidewaysTests).
    @inline(never) static func tallInnerWindow() -> (turns: PhoneTurns, look: InnerLook) {
        var s = InnerAlbumsTests.wide()  // set up, signed in, on the main menu, album screen shown
        let turns = PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 669)
        send(&s, .screenShape(PhoneScreen.sent(PhoneScreen.shape(width: 669, height: 951), displayShortSide: 669)))
        return (turns, s.innerLook)
    }
}
