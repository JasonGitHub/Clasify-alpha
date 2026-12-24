import Testing
@testable import ClasifyCore

/// #1293 (Jason's BUILD OK 15:55 JST 12-24): after a close of the Duo, the front screen stays
/// hidden while the window is still wide on the outer display, and shows once it is tall.
@Suite struct DuoFoldCoverTests {
    @Test func aWideWindowOnTheOuterDisplayHidesTheFrontScreenUntilItIsTall() {
        // Just after the close: the inner display's wide window on the outer display (466 pt short side).
        #expect(PhoneScreen.foldCovered(width: 951, height: 669, displayShortSide: 466))
        #expect(PhoneScreen.foldCovered(width: 700, height: 466, displayShortSide: 466))
        // Turned upright: the front screen shows.
        #expect(!PhoneScreen.foldCovered(width: 466, height: 700, displayShortSide: 466))
        #expect(!PhoneScreen.foldCovered(width: 466, height: 466, displayShortSide: 466))  // square: not wide
    }

    @Test func phonesAndTheInnerDisplayNeverHideIt() {
        for side in [0.0, 320, 375, 402, 440] {  // phones turned on their side, and no display yet
            #expect(!PhoneScreen.foldCovered(width: 956, height: side, displayShortSide: side), "\(side)")
        }
        // The open Duo's inner display held wide, and an iPad.
        #expect(!PhoneScreen.foldCovered(width: 951, height: 669, displayShortSide: 669))
        #expect(!PhoneScreen.foldCovered(width: 1180, height: 820, displayShortSide: 820))
        // The bounds: the outer display starts at phoneMaxSide; the inner display at innerMinSide.
        #expect(PhoneScreen.foldCovered(width: 900, height: 500, displayShortSide: PhoneScreen.phoneMaxSide))
        #expect(!PhoneScreen.foldCovered(width: 900, height: 500, displayShortSide: PhoneScreen.innerMinSide))
    }
}
