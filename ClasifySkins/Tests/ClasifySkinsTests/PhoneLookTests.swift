import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-202 step 3: the iPhone body's places, from the phone's size and safe area (E5).
@Suite(.timed) @MainActor struct PhoneLookTests {
    func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.01 }

    /// The classic feel's wheel top (Jason 19:30 JST 12-12): 54/125 of the space the wheel
    /// leaves, plus 20 points on a 440 point phone.
    func wheelCenter(_ look: PhoneLook, space: CGFloat, width: CGFloat) -> CGFloat {
        look.screen.maxY + (space - look.wheel.width) * 54 / 125 + look.wheel.width / 2 + 20 * width / 440
    }

    @Test func theIPhone16PlacesTheScreenAndTheWheel() {
        let look = PhoneLook(size: CGSize(width: 393, height: 852), safe: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0), screenHeight: 284.5)
        #expect(near(look.screen.width, 393 * 0.889) && near(look.scale, 393 * 0.889 / 300))
        #expect(near(look.screen.minX, (393 - 393 * 0.889) / 2) && near(look.screen.minY, 59 + 31))
        #expect(near(look.screen.height, 284.5 * look.scale))
        let space = 852 - 34 - look.screen.maxY
        #expect(near(look.wheel.width, 0.70 * 393) && near(look.wheel.midX, 393 / 2))
        #expect(near(look.wheel.midY, wheelCenter(look, space: space, width: 393)))
    }

    @Test func theProMaxWheelIs308PointsWith85AboveAnd65Below() {
        let look = PhoneLook(size: CGSize(width: 440, height: 956), safe: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0), screenHeight: 284.5)
        #expect(near(look.wheel.width, 308))
        #expect(abs(look.wheel.minY - look.screen.maxY - 85) < 0.5)  // the gap under the screen
        #expect(abs(956 - 34 - look.wheel.maxY - 65) < 0.5)  // above the Home indicator's space
        #expect(near(look.wheel.width * PhoneLook.buttonShare, 0.357 * 308))  // the center: 110 points
    }

    @Test func anIPhoneSEHasASmallerGapAndItsSpaceEnds16PointsAboveTheBottom() {
        let look = PhoneLook(size: CGSize(width: 375, height: 667), safe: EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0), screenHeight: 284.5)
        #expect(near(look.screen.minY, 20 + 14))
        let space = 667 - 16 - look.screen.maxY
        // The SE's wheel is limited by the space: about 235 points.
        #expect(near(look.wheel.width, 0.78 * space) && look.wheel.width < 0.70 * 375)
        #expect(abs(look.wheel.width - 235) < 1)
        #expect(near(look.wheel.midY, wheelCenter(look, space: space, width: 375)))
        #expect(look.wheel.maxY <= 667 - 16)  // it still fits above the space's end
    }

    @Test func theLowerWheelNeverPassesTheSpacesEnd() {
        // On a phone this short the 20 point drop would pass the end, so the wheel's bottom
        // stops at the space's end.
        let look = PhoneLook(size: CGSize(width: 393, height: 500), safe: EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0), screenHeight: 284.5)
        let end: CGFloat = 500 - 16
        #expect(look.wheel.maxY <= end + 0.01)
        let space = end - look.screen.maxY
        #expect(look.wheel.midY < wheelCenter(look, space: space, width: 393) - 0.01)
    }

    @Test func aShortSpaceMakesTheWheelSmaller() {
        let look = PhoneLook(size: CGSize(width: 393, height: 700), safe: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0), screenHeight: 284.5)
        let space = 700 - 34 - look.screen.maxY
        #expect(near(look.wheel.width, 0.78 * space) && look.wheel.width < 0.70 * 393)
    }

    @Test func theWheelLabelsScaleWithTheWheel() {
        let spots = ClickWheel.labelSpots(size: ClickWheel.size * 1.2)
        #expect(near(spots[.menu]?.x ?? 0, 112.5 * 1.2) && near(spots[.menu]?.y ?? 0, 18.5 * 1.2))
        #expect(near(spots[.play]?.y ?? 0, (190.4 + 16) * 1.2))
    }
}
