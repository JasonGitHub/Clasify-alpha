import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-202 step 3: the iPhone body's places, from the phone's size and safe area (E5).
@Suite @MainActor struct PhoneLookTests {
    func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.01 }

    /// The classic feel's wheel top (Jason 19:30 JST 12-12): 54/125 of the space the wheel
    /// leaves, plus 20 points on a 440 point phone.
    func wheelCenter(_ look: PhoneLook, space: CGFloat, width: CGFloat) -> CGFloat {
        look.screen.maxY + (space - look.wheel.width) * 54 / 125 + look.wheel.width / 2 + 20 * width / 440
    }






    /// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23): the spec's numbers on the
    /// 466 x 678 point display, with Designer 2's MATCH numbers for the 3 point ring.

    /// Another short size keeps the layout centered and inside the display, above the safe area.
}
