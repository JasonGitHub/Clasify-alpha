import AppKit
import ClasifyCore
import Foundation
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-196 (card DB.1 A, Jason 23:28 JST 12-03): the Body spin. A half turn as the color spin,
/// with smoothstep in time: the old body turns 0 to 90° and goes to `bodyMiddle` tall, then the
/// new body turns −90° to 0 from `bodyMiddle` tall to its own size. No crossfade at 90°.
@Suite @MainActor struct K3DBodySpinTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    static let start = Date(timeIntervalSinceReferenceDate: 1_000)

    /// The time at which the spin is at `degrees` of its half turn.
    static func time(_ degrees: Double, turn: Double) -> Date {
        var (lo, hi) = (0.0, 1.0)
        for _ in 0..<60 {
            let mid = (lo + hi) / 2
            if 180 * K3DRenderer.smooth(mid) < degrees { lo = mid } else { hi = mid }
        }
        return start.addingTimeInterval(K3DFlip.spinFade + turn * hi)
    }

    static func spin(_ from: K3DBody, _ to: K3DBody, turn: Double = K3DFlip.spinPick) -> K3DFlip {
        K3DFlip.bodySpin(turn: turn, from: from, to: to, fromColor: .silver, toColor: .silver, at: start, screen: { nil }, old: { nil })
    }

    /// Both bodies are `bodyMiddle` tall at 90° (sqrt(613 × 518) = 563.5), and their own size at the ends.

    /// The pose, the drawn body, the scale and the 2D device through the spin.

    /// The colors are the drawn body's, so the classic's and the silver nano's pictures (same
    /// tint) never mix; the color spin keeps its quad and its own colors.

    /// A pick before 90° changes the body that comes in.

    /// A pick after 90° waits for one more spin: the 2D device (the next body already) stays
    /// hidden to the end of this spin, then shows again at rest.

    /// A color spin holds its body to the end when the Body changed after its 90° (Codex on #561).

    /// The shadow's trail leaves out the poses of the other body across the swap at 90°.

    /// For MATCH: frames at 0, 45, 89, 91, 135 and 180°, Classic to Nano and Nano to Classic, on
    /// Pick Your myPod, at 2x on purple, composed as `K3DFlipView` shows them: the drawn body at
    /// its scale, its shadow, and the new body's 2D device at its fade. One fixed canvas, the
    /// device's center at its center. PNGs: `pocket-k3d-bodyspin-<from>-<to>-<degrees>.png`.

    /// For MATCH (Designer 2, CTO 12-04): the swap at 90°. Each body as the spin draws it at 80,
    /// 85 and 89° (the old body) and 91, 95 and 100° (the new one), alone, with no 2D device.
    /// The drawn heights at 89 and 91° are within 1 % of each other, so the body does not jump
    /// in height at the swap. PNGs: `pocket-k3d-swap-<from>-<to>-<degrees>.png`, on clear.
}
