import Foundation
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-119 (build 269: pale strips beside the body edge-on in a color spin): at a still pose the
/// shadow's cut is the drawn body's outline, within 2 pt, also near 90°. The strips came from the
/// Metal frame showing a frame after `K3DShadow` (`presentsWithTransaction` now joins them).
@Suite @MainActor struct K3DShadowCutTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }


    /// The body's horizontal extent in points, at a pose, at 1x: pixels with alpha over `alpha`.
    func extent(_ renderer: K3DRenderer, angle: Double, lift: Double, tilt: Double, alpha: UInt8 = 64) throws -> (CGFloat, CGFloat) {
        let size = PocketSkin.size
        let bytes = try #require(renderer.image(K3DPose(angle: angle, lift: lift, tilt: tilt), screen: nil, size: size, scale: 1))
        let w = Int(size.width), h = Int(size.height)
        var x0 = w, x1 = -1
        for y in stride(from: 0, to: h, by: 2) {
            for x in 0..<w where bytes[(y * w + x) * 4 + 3] > alpha {
                x0 = min(x0, x)
                x1 = max(x1, x)
            }
        }
        return (CGFloat(x0), CGFloat(x1 + 1))
    }

    /// CLA-119 (build 275, 60 fps: the gap stayed while the body widens): in a color spin, at
    /// every frame, the cut lies inside the body of this frame AND of the frame before, within
    /// 2 pt. So a body that shows up to a frame late still covers the cut's edge.

    /// At rest, and in a drag that holds still, the cut is exactly the pose's own, as before.

    /// CLA-118 row 3 (change 310): a drag tilts the closed device up to 35°. At a still pose at
    /// that tilt, the cut lies inside the drawn body (any covered pixel), within 2 pt, both ways.
}
