import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-202 step 1: the screen's sizes are one value. Its defaults are the Mac's, so the Mac's
/// look does not change; the picture tests guard the look itself.
@Suite @MainActor struct PocketMeasuresTests {
    @Test func theDefaultsAreTheMacsValues() {
        let m = PocketMeasures()
        #expect(m.screenHeight == Pocket.screenHeight)
        #expect(m.nowCoverSide == 126.6 && m.nowCoverLeft == 9 && m.nowCoverTop == 14.6)
        // CLA-228 (Jason 20:23 JST 12-12): a 46 unit reflection, 0.48 to 0.16 at 83 % to 0.
        #expect(m.nowReflection == 46 && m.nowReflectionFade == [FadeStop(0.48, at: 0), FadeStop(0.16, at: 0.83), FadeStop(0, at: 1)])
        #expect(m.nowTilt == 0.001259 && m.nowTextLeft == 150.6)
        // CLA-228 (Jason 20:48 JST 12-12): the Mac's lines lower; the nano keeps the old tops.
        #expect(m.nowTextTops == [44.59, 63.16, 79.46, 114.56])
        for color in K3DBody.NanoColor.allCases {
            #expect(PocketBodyPart.nano(color).measures.nowTextTops == [36.3, 57.2, 74, 91.4])
        }
        #expect(m.flowSide == 120 && m.flowTop == 22 && m.flowFirst == 68 && m.flowStep == 27)
        #expect(m.flowPerspective == 86 && m.flowSpread == 44 && m.panelMin == 188 && m.panelMax == 197)
        #expect(m.artSide == 250)
        #expect(m.nowRoom() == Labels.nowRoom(art: true))
    }

    @Test func thePhonesScreenIsTallerWithRowsOf29AndAHalf() {
        #expect(PocketMeasures.phone.screenHeight == 284.5)
        #expect((PocketMeasures.phone.screenHeight - 19) / 9 == 29.5)
        #expect(PocketBodyPart.phone.measures == .phone && PocketBodyPart.classic.measures == PocketMeasures())
    }

    /// CLA-202 step 5: the four layouts redrawn for the taller screen (E5).
    @Test func thePhonesFourLayoutsUseDesigner2sMeasures() {
        let m = PocketMeasures.phone
        // Main menu covers: the pane's height + 25, centered in the 150 point pane.
        #expect(m.artSide == 309.5 && (150 - m.artSide) / 2 == -79.75 && (m.screenHeight - m.artSide) / 2 == -12.5)
        // Now Playing.
        #expect(m.nowCoverSide == 150 && m.nowCoverLeft == 9 && m.nowCoverTop == 18 && m.nowReflection == 54.5)
        #expect(m.nowReflectionFade == PocketMeasures().nowReflectionFade)  // CLA-228: the Mac's fade
        #expect(abs(m.nowTilt - 0.001259 / 1.185) < 1e-12 && m.nowTextLeft == 176.8 && m.nowTextTops == [51.3, 70.3, 86.6, 121.7])
        // Cover Flow: the strip x 1.2; the names 22 under the covers.
        #expect(abs(m.flowSide - 144) < 1e-9 && m.flowTop == 34 && abs(m.flowPerspective - 103.2) < 1e-9)
        #expect(abs(CoverFlowStrip.pose(1, measures: m).x - 81.6) < 1e-9 && abs(CoverFlowStrip.pose(2, measures: m).x - 114) < 1e-9)
        #expect(abs(CoverFlowStrip.pose(1, spread: 1, measures: m).x - (81.6 + 52.8)) < 1e-9)
        // The song panel: 247.5 high at every length.
        #expect(AlbumPanel.height(songs: 1, m: m) == 247.5 && AlbumPanel.height(songs: 40, bar: true, m: m) == 247.5)
        // The flights land on the phone's Now Playing cover.
        let landed = CGPoint.zero.applying(FlyEffect(fly: 1, m: m).effectValue(size: CGSize(width: 244, height: 247.5)))
        #expect(abs(landed.x - (9 - 28)) < 0.01 && abs(landed.y - (18 - 9)) < 0.01)
        let leapt = CGPoint.zero.applying(LeapEffect(leap: 1, m: m).effectValue(size: CGSize(width: 144, height: 144)))
        #expect(abs(leapt.x - 9) < 0.01 && abs(leapt.y - 18) < 0.01)
        // The shuffle and repeat slider drops with the progress bar, so its first label (159.3)
        // clears the cover (18 + 150). CLA-228: the longer reflection runs on behind the slider,
        // which draws over it, as on the Mac.
        #expect(PocketMeasures().sliderDrop == 0 && m.sliderDrop == 284.5 - Pocket.screenHeight)
        #expect(159.3 + m.sliderDrop > m.nowCoverTop + m.nowCoverSide)
    }
}
