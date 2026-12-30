import CoreGraphics
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-196: the nano's numbers beside the classic's. (The `nano.try` test switch is gone: the
/// Body setting draws the nano. With it off, the classic draws as before.)
@Suite struct K3DTryTests {
    /// The nano has no parts, so `K3DFlip.canOpen` is false with it on: no take-apart.

    /// The 3D body's shadow comes from the drawn body: the nano's front is 22 pt wider and 95 pt
    /// shorter than the classic's. Each is centered in its own frame, the drawn body's size (the
    /// window follows the body). The classic is as before.

    // CLA-196, the nano at rest. The classic's numbers do not move.



    /// The nano's wheel input: its bigger button, and the keys where its wheel has them.

    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    /// The 3D nano at rest is the 2D nano's size: 388 x 518 at 2x, on a larger canvas.

    /// The nano's 3D front at rest shows the 2D picture (the 2D layer), as the classic's does:
    /// a red picture makes the plate red.

    static func opaqueBox(_ bytes: [UInt8], _ w: Int, _ h: Int) -> CGRect {
        var x0 = w, y0 = h, x1 = -1, y1 = -1
        for y in 0..<h {
            for x in 0..<w where bytes[(y * w + x) * 4 + 3] > 127 {
                x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
            }
        }
        return CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)
    }

    static func solid(width: Int, height: Int) -> CGImage? {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context?.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context?.makeImage()
    }

    /// The nano's wheel is the classic's, drawn at its size: a key under the pointer changes only
    /// its own label, in place, at the 3D model's spot (no offset light edge). A pressed button
    /// darkens the button.
}
