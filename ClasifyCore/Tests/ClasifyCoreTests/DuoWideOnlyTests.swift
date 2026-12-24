import Testing
@testable import ClasifyCore

/// #1267 (Jason's BUILD OK 02:30 JST 12-24): the open Duo always shows the album screen, turned
/// on its side if held upright. On the Duo's inner display, with the album screen allowed, the app
/// turns only the wide ways; phones, iPads and the Duo's outer display turn as before.
@Suite struct DuoWideOnlyTests {
    @Test func theInnerDisplayTurnsOnlyWide() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theInnerDisplayTurnsOnlyWide") }

        #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: 669) == .wideOnly)
        #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: PhoneScreen.innerMinSide) == .wideOnly)
        #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: 743) == .wideOnly)
        // Album screen not allowed (welcome, sign-in, pay, errors: #1265): upright, as today.
        #expect(PhoneScreen.turning(sidewaysAllowed: false, displayShortSide: 669) == .upright)
        #expect(PhoneScreen.iPadMinSide == 744)
    }

    @Test func phonesIPadsAndTheOuterDisplayTurnAsBefore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) phonesIPadsAndTheOuterDisplayTurnAsBefore") }

        for side in [320.0, 375, 402, 414, 440] {
            #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: side) == .any, "\(side)")
        }
        // An iPad running the iPhone app (CTO 12-24: Jason's OK is for the Duo only).
        for side in [744.0, 820, 834, 1024] {
            #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: side) == .any, "\(side)")
        }
        #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: 466) == .upright)  // the outer display
        #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: 0) == .upright)  // no display yet
        for side in [0.0, 375, 466, 669, 744] {
            #expect(PhoneScreen.turning(sidewaysAllowed: false, displayShortSide: side) == .upright, "\(side)")
            #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: side, innerScreenShown: false) == .upright)
        }
        // The Bool of #1184 is "not upright".
        #expect(PhoneScreen.turns(sidewaysAllowed: true, displayShortSide: 669))
        #expect(!PhoneScreen.turns(sidewaysAllowed: true, displayShortSide: 466))
    }

    /// iOS names the ways by the display's native size: on a natively wide display the wide way is
    /// "portrait". Which one the Duo's inner display is, only the Simulator shows.
    @Test func wideOnlyAsksForTheDisplaysWideWays() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) wideOnlyAsksForTheDisplaysWideWays") }

        #expect(PhoneTurns.wideOnly.mask(nativeWide: false) == .landscape)
        #expect(PhoneTurns.wideOnly.mask(nativeWide: true) == .portrait)
        for wide in [false, true] {
            #expect(PhoneTurns.upright.mask(nativeWide: wide) == .portrait)
            #expect(PhoneTurns.any.mask(nativeWide: wide) == .allButUpsideDown)
        }
        #expect([PhoneTurns.upright, .any, .wideOnly].map(\.word) == ["not allowed", "allowed", "wide only"])
    }

    /// The answer does not depend on the window's shape, so turning the window never changes it
    /// (no loop): tall before the turn, wide after, the inner display asks wide only both times.
    @Test func theAnswerHoldsAcrossTheTurn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAnswerHoldsAcrossTheTurn") }

        #expect(Self.turning(wide: false) == .wideOnly)
        #expect(Self.turning(wide: true) == .wideOnly)
    }

    /// F7 changes: the open Duo turned upright keeps the album screen. iOS keeps the window wide
    /// (wide only), so the store keeps `.wide` and the albums show.
    @Test func turnedUprightTheInnerDisplayKeepsTheAlbums() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) turnedUprightTheInnerDisplayKeepsTheAlbums") }

        #expect(Self.albumsAfterUprightHold())
    }

    /// F9 and the screens of #1265: with the pay screen on the stack the album screen may not
    /// show, so the inner display stays upright, as today.
    @Test func thePayScreenKeepsTheInnerDisplayUpright() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePayScreenKeepsTheInnerDisplayUpright") }

        #expect(Self.payTurning() == .upright)
    }

    // Each state in its own frame (macOS test thread stack: SidewaysTests).
    @inline(never) static func turning(wide: Bool) -> PhoneTurns {
        let s = wide ? InnerAlbumsTests.wide() : InnerAlbumsTests.apple()
        return PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, displayShortSide: 669)
    }

    @inline(never) static func albumsAfterUprightHold() -> Bool {
        var s = InnerAlbumsTests.wide()
        // Held upright: the mask asks wide only, so iOS sends the wide window again, not a tall one.
        let turns = PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, displayShortSide: 669)
        send(&s, .screenShape(PhoneScreen.sent(PhoneScreen.shape(width: 951, height: 669), displayShortSide: 669)))
        return turns == .wideOnly && s.phoneScreen == .wide && s.innerLook == .albums
    }

    @inline(never) static func payTurning() -> PhoneTurns {
        var s = InnerAlbumsTests.wide()
        s.stack.append(Frame(screen: .pay))
        return PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, displayShortSide: 669)
    }
}
