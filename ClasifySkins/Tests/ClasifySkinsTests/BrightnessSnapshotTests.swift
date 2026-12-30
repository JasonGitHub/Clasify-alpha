import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-360 (Jason "ok" 14:46 JST 12-17): the iPhone's Brightness setting dims the drawn screen,
/// every pixel x `screenDim` in the space it is blended in, as the mock's CSS `brightness()`. The body and the wheel
/// stay. Real-size pictures (2x and 1x, SE and Pro Max) for Designer 2's MATCH:
/// `phone-<phone>-cla360-<state>.png` (`-1x` for 1x).
extension PocketSnapshotTests {
    /// The sRGB bytes of a bitmap at pixel `x`, `y`.
    func srgb(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> [Int] {
        let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .clear
        return [c.redComponent, c.greenComponent, c.blueComponent].map { Int(($0 * 255).rounded()) }
    }

    /// The bytes of a bitmap at pixel `x`, `y` in its own color space, the one it was drawn and
    /// blended in. `ImageRenderer.cgImage` on the Mac is not sRGB (run on 2634841: a blend there
    /// read back as sRGB is up to 19 levels from x f, as a gamma 1.8 space gives; drawn into an
    /// sRGB context the same: SwiftUI blends in its own space on the Mac). On the iPhone it blends
    /// with the screen's sRGB curve, so there the dim should be sRGB x f, as the mock's CSS
    /// `brightness()`: not proven here, a simulator or TestFlight picture proves it.
    func own(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> [Int] {
        let c = bitmap.colorAt(x: x, y: y) ?? .clear
        return [c.redComponent, c.greenComponent, c.blueComponent].map { Int(($0 * 255).rounded()) }
    }

    /// The black overlay at 1 − f is each pixel x f, within one level: gradients, a picture, text
    /// and the glass's white. At full it draws nothing.

    /// The whole phone at 50 (f 0.7): every screen pixel of each screen is the full one x 0.7, the
    /// toast and the covers too; the body beside the screen and the wheel stay as they are. Read in
    /// the picture's own space, where `ImageRenderer` blended (see `own`).
    /// The Brightness screen itself is not here: its bar shows the level, so it differs by design
    /// (its pictures are in `brightnessPicturesForTheDesignCheck`).

    /// Designer 2's MATCH (spec states 1-5), 2x and 1x, SE and Pro Max.
}
