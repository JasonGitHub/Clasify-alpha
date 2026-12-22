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
        #expect(m.flowPerspective == 86 && m.flowSpread == 44 && m.panelMin == 188 && m.panelMax == 188)  // #1167: always 188
        // #828: the Mac's strip keeps its 1/4 reflection, 0.35 to 0, and picks covers by its side.
        #expect(m.flowPixelSide == m.flowSide && m.flowReflectionRatio == 0.25)
        #expect(m.flowReflectionFade == [FadeStop(0.35, at: 0), FadeStop(0, at: 1)])
        #expect(m.artSide == 250)
        #expect(m.nowRoom() == Labels.nowRoom(art: true))
    }

    /// #828: a fade's opacity between its stops; the Mac's strip fade gives 0.35 x (1 - location).
    @Test func aFadesOpacityRunsStraightBetweenItsStops() {
        let mac = PocketMeasures().flowReflectionFade
        for location in [0, 0.83, 1] as [CGFloat] {
            #expect(FadeStop.opacity(of: mac, at: location) == 0.35 * Double(1 - location))
        }
        let now = PocketMeasures().nowReflectionFade
        #expect(FadeStop.opacity(of: now, at: 0.83) == 0.16 && FadeStop.opacity(of: now, at: 1) == 0)
        #expect(abs(FadeStop.opacity(of: now, at: 0.415) - 0.32) < 1e-12)
        #expect(FadeStop.opacity(of: [], at: 0.5) == 0)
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
        #expect(m.nowCoverSide == 150 && m.nowCoverLeft == 9 && m.nowCoverTop == 24 && m.nowReflection == 54.5)
        // #828 (Jason 11:37 JST 12-14): one fade for Now Playing and Cover Flow, 0.35 to 0.
        #expect(m.nowReflectionFade == [FadeStop(0.35, at: 0), FadeStop(0, at: 1)])
        #expect(PocketMeasures().nowReflectionFade != m.nowReflectionFade)  // the Mac keeps CLA-228's
        #expect(abs(m.nowTilt - 0.001259 / 1.185) < 1e-12 && m.nowTextLeft == 176.8 && m.nowTextTops == [57.3, 76.3, 92.6, 127.7])
        // Cover Flow (#828): 161.3 covers at 24.3, 89 then 28.6 apart, depth 115.6, with Now
        // Playing's reflection; covers are still picked by the old 144 side.
        #expect(m.flowSide == 161.3 && m.flowTop == 24.3 && m.flowFirst == 89 && m.flowStep == 28.6 && m.flowPerspective == 115.6)
        #expect(abs(m.flowPixelSide - 144) < 1e-9)
        #expect(m.flowReflectionRatio == 54.5 / 150 && m.flowReflectionFade == m.nowReflectionFade)
        #expect(abs(CoverFlowStrip.pose(1, measures: m).x - 89) < 1e-9 && abs(CoverFlowStrip.pose(2, measures: m).x - 117.6) < 1e-9)
        #expect(abs(CoverFlowStrip.pose(1, spread: 1, measures: m).x - (89 + 46.8)) < 1e-9)  // CLA-327: 6 closer
        // The song panel: 247.5 high at every length.
        #expect(AlbumPanel.height(songs: 1, m: m) == 247.5 && AlbumPanel.height(songs: 40, m: m) == 247.5)
        // #1167: the tall iPhone keeps its 41 bar and rows of 23; only the Mac's are 44 and 24.
        #expect(m.panelBar == 41 && m.panelRow == 23 && AlbumPanel.scroll(off: 2, songs: 20, height: 247.5, m: m) == 46)
        #expect(PocketMeasures().panelBar == 44 && PocketMeasures().panelRow == 24)
        // The flights land on the phone's Now Playing cover.
        let landed = CGPoint.zero.applying(FlyEffect(fly: 1, m: m).effectValue(size: CGSize(width: 244, height: 247.5)))
        #expect(abs(landed.x - (9 - 28)) < 0.01 && abs(landed.y - (24 - 9)) < 0.01)
        let leapt = CGPoint.zero.applying(LeapEffect(leap: 1, m: m).effectValue(size: CGSize(width: 161.3, height: 161.3)))
        #expect(abs(leapt.x - 9) < 0.01 && abs(leapt.y - 24) < 0.01)
        // #828: the leap starts on the new middle cover; its reflection is the same all the way.
        let start = CGPoint.zero.applying(LeapEffect(leap: 0, m: m).effectValue(size: CGSize(width: 161.3, height: 161.3)))
        #expect(abs(start.x - (150 - 161.3 / 2)) < 0.01 && abs(start.y - 24.3) < 0.01)
        let r0 = CoverLeap.reflection(0, m: m), r1 = CoverLeap.reflection(1, m: m)
        #expect(abs(r0.height - 161.3 * 54.5 / 150) < 1e-9 && abs(r1.height - r0.height) < 1e-9)
        #expect(r0.fade == m.nowReflectionFade && r1.fade == m.nowReflectionFade)
        // The shuffle and repeat slider drops with the progress bar, so its first label (159.3)
        // clears the cover (24 + 150, CLA-305). CLA-228: the longer reflection runs on behind the slider,
        // which draws over it, as on the Mac.
        #expect(PocketMeasures().sliderDrop == 0 && m.sliderDrop == 284.5 - Pocket.screenHeight)
        #expect(PocketMeasures().nowRowLift == 0 && m.nowRowLift == 6)  // CLA-305
        #expect(159.3 + m.sliderDrop - m.nowRowLift > m.nowCoverTop + m.nowCoverSide)
    }
}
