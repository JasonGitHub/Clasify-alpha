import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-202 step 1: the screen's sizes are one value. Its defaults are the Mac's, so the Mac's
/// look does not change; the picture tests guard the look itself.
@Suite @MainActor struct PocketMeasuresTests {
    @Test func theDefaultsAreTheMacsValues() {
        let m = PocketMeasures()
        #expect(m.screenHeight == Pocket.screenHeight)
        #expect(m.nowCoverSide == 126.6 && m.nowCoverLeft == 9 && m.nowCoverTop == 14.6 && m.nowReflection == 22)
        #expect(m.nowTilt == 0.001259 && m.nowTextLeft == 150.6 && m.nowTextTops == [36.3, 57.2, 74, 91.4])
        #expect(m.flowSide == 120 && m.flowTop == 22 && m.flowFirst == 68 && m.flowStep == 27)
        #expect(m.flowPerspective == 86 && m.flowSpread == 44 && m.panelMin == 188 && m.panelMax == 197)
        #expect(m.artSide == 250)
        #expect(m.nowRoom(art: true) == Labels.nowRoom(art: true) && m.nowRoom(art: false) == Labels.nowRoom(art: false))
    }

    @Test func thePhonesScreenIsTallerWithRowsOf29AndAHalf() {
        #expect(PocketMeasures.phone.screenHeight == 284.5)
        #expect((PocketMeasures.phone.screenHeight - 19) / 9 == 29.5)
        #expect(PocketBodyPart.phone.measures == .phone && PocketBodyPart.classic.measures == PocketMeasures())
    }
}
