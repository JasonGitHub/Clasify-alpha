import Testing
@testable import ClasifyCore

/// #1293 (Jason's BUILD OK 15:55 JST 12-24): after a close of the Duo, the front screen stays
/// hidden while the window is still wide on the outer display, and shows once it is tall.
@Suite struct DuoFoldCoverTests {
    @Test func aWideWindowOnTheOuterDisplayHidesTheFrontScreenUntilItIsTall() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aWideWindowOnTheOuterDisplayHidesTheFrontScreenUntilItIsTall") }

        // Just after the close: the inner display's wide window on the outer display (466 pt short side).
        #expect(PhoneScreen.foldCovered(width: 951, height: 669, displayShortSide: 466))
        #expect(PhoneScreen.foldCovered(width: 700, height: 466, displayShortSide: 466))
        // Turned upright: the front screen shows.
        #expect(!PhoneScreen.foldCovered(width: 466, height: 700, displayShortSide: 466))
        #expect(!PhoneScreen.foldCovered(width: 466, height: 466, displayShortSide: 466))  // square: not wide
    }

    @Test func phonesAndTheInnerDisplayNeverHideIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) phonesAndTheInnerDisplayNeverHideIt") }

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

/// #1293 (CTO 12-24): the cover starts only for a close seen in front, never on the way to the
/// background (the outer display's own wide window for about 3 s, Builder 4's log of 12-23).
@Suite struct DuoFoldCoverStartTests {
    @Test func aCloseInFrontStartsTheCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCloseInFrontStartsTheCover") }

        // The size before was on the inner display (669 pt); now wide on the outer one (466 pt).
        #expect(PhoneScreen.foldCoverStarts(width: 951, height: 669, displayShortSide: 466, fromShortSide: 669, inFront: true))
        #expect(PhoneScreen.foldCoverStarts(width: 951, height: 669, displayShortSide: 466, fromShortSide: PhoneScreen.innerMinSide, inFront: true))
    }

    @Test func theWayToTheBackgroundNeverStartsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWayToTheBackgroundNeverStartsIt") }

        // The closed Duo's own wide window on the way to the background: it comes from the outer display.
        #expect(!PhoneScreen.foldCoverStarts(width: 951, height: 669, displayShortSide: 466, fromShortSide: 466, inFront: true))
        #expect(!PhoneScreen.foldCoverStarts(width: 951, height: 669, displayShortSide: 466, fromShortSide: 466, inFront: false))
        // A close seen in the background (sizes while not in front) never starts it either.
        #expect(!PhoneScreen.foldCoverStarts(width: 951, height: 669, displayShortSide: 466, fromShortSide: 669, inFront: false))
    }

    @Test func nothingElseStartsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nothingElseStartsIt") }

        // The first size (no display before), an iPad display before, a tall window, phones, the inner display.
        #expect(!PhoneScreen.foldCoverStarts(width: 951, height: 669, displayShortSide: 466, fromShortSide: 0, inFront: true))
        #expect(!PhoneScreen.foldCoverStarts(width: 951, height: 669, displayShortSide: 466, fromShortSide: 820, inFront: true))
        #expect(!PhoneScreen.foldCoverStarts(width: 466, height: 700, displayShortSide: 466, fromShortSide: 669, inFront: true))
        #expect(!PhoneScreen.foldCoverStarts(width: 956, height: 440, displayShortSide: 440, fromShortSide: 440, inFront: true))
        #expect(!PhoneScreen.foldCoverStarts(width: 951, height: 669, displayShortSide: 669, fromShortSide: 466, inFront: true))  // the open
    }
}

/// #1293 (CTO 12-24): the cover never stays on past its time limit, even if no tall size comes.
@Suite struct DuoFoldCoverLimitTests {
    @Test func theCoverEndsAtTheLimit() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCoverEndsAtTheLimit") }

        #expect(PhoneScreen.foldCoverLimit == 2.0)
        #expect(!PhoneScreen.foldCoverExpired(hiddenFor: 0))
        #expect(!PhoneScreen.foldCoverExpired(hiddenFor: 1.99))
        #expect(PhoneScreen.foldCoverExpired(hiddenFor: PhoneScreen.foldCoverLimit))
        #expect(PhoneScreen.foldCoverExpired(hiddenFor: 60))
    }

    @Test func theLimitIsLongerThanTheTurnWaitAndTheFade() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLimitIsLongerThanTheTurnWaitAndTheFade") }

        // A normal close (tall size, up to 0.6 s turn wait, 0.33 s fade) ends well before the limit.
        #expect(PhoneScreen.foldCoverLimit > 0.6 + 0.33)
    }
}
