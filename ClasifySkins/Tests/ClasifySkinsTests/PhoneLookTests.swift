import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-202 step 3: the iPhone body's places, from the phone's size and safe area (E5).
@Suite @MainActor struct PhoneLookTests {
    func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.01 }

    @Test func theIPhone16PlacesTheScreenAndTheWheel() {
        let look = PhoneLook(size: CGSize(width: 393, height: 852), safe: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0), screenHeight: 225)
        #expect(near(look.screen.width, 393 * 0.889) && near(look.scale, 393 * 0.889 / 300))
        #expect(near(look.screen.minX, (393 - 393 * 0.889) / 2) && near(look.screen.minY, 59 + 31))
        #expect(near(look.screen.height, 225 * look.scale))
        let space = 852 - 34 - look.screen.maxY
        #expect(near(look.wheel.width, 252) && near(look.wheel.midX, 393 / 2))
        #expect(near(look.wheel.midY, look.screen.maxY + 0.495 * space))
    }

    @Test func anIPhoneSEHasASmallerGapAndItsSpaceEnds16PointsAboveTheBottom() {
        let look = PhoneLook(size: CGSize(width: 375, height: 667), safe: EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0), screenHeight: 225)
        #expect(near(look.screen.minY, 20 + 14))
        let space = 667 - 16 - look.screen.maxY
        #expect(near(look.wheel.width, min(252 * 375 / 393, 0.78 * space)))
        #expect(near(look.wheel.midY, look.screen.maxY + 0.495 * space))
    }

    @Test func aShortSpaceMakesTheWheelSmaller() {
        let look = PhoneLook(size: CGSize(width: 393, height: 700), safe: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0), screenHeight: 284.5)
        let space = 700 - 34 - look.screen.maxY
        #expect(near(look.wheel.width, 0.78 * space) && look.wheel.width < 252)
    }

    @Test func theWheelLabelsScaleWithTheWheel() {
        let spots = ClickWheel.labelSpots(size: ClickWheel.size * 1.2)
        #expect(near(spots[.menu]?.x ?? 0, 112.5 * 1.2) && near(spots[.menu]?.y ?? 0, 18.5 * 1.2))
        #expect(near(spots[.play]?.y ?? 0, (190.4 + 16) * 1.2))
    }
}
