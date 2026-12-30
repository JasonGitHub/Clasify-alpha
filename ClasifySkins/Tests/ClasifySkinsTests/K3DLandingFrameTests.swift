import AppKit
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-405 (frame test on main b04fd2f, frame f00335: the flat 2D device was back, and the 3D body
/// still showed behind it, turned by 31.7 degrees): after a pause of the main thread the angle went
/// from -31.7 to 0 in one step. The 2D device came back in that update, but the 3D frame at 0 was
/// skipped, as an older frame waited for its commit. The frame that ends a turn is a hand-over
/// frame: it is drawn in the same transaction as the 2D device's change.
@MainActor struct K3DLandingFrameTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    /// A view that last drew the body with its shadow at `angle` degrees, about `center`.
    private func lastDrawn(at angle: Double, center: CGPoint, body: K3DBody = .classic) -> K3DLayerView {
        let view = K3DLayerView()
        view.shape = body
        view.frame = NSRect(x: 0, y: 0, width: 888, height: 1018)
        view.drawnShows = (body: true, shadow: true)
        view.drawnPlace = (center, view.bounds.size)
        view.drawnAngle = angle
        return view
    }

    /// The body was drawn at `drawn` degrees, and `waiting` frames are in a transaction that has not
    /// committed yet. Then a frame at `angle` is asked for. Returns whether the gate skipped it.
    private func skips(drawn: Double, angle: Double, body: K3DBody = .classic, waiting: Int = 1) throws -> Bool {
        let renderer = try #require(K3DRenderer.renderer(for: body)), center = CGPoint(x: 444, y: 511.5)
        let view = lastDrawn(at: drawn, center: center, body: body)
        for _ in 0..<waiting { view.presentedInTransaction() }
        _ = renderer.draw(in: view, pose: K3DPose(angle: angle, black: false, tint: body.tint, shadow: true), center: center)
        return view.presentGate.redraw
    }



    /// The 2D device starts to come back at 2 degrees, not at 0. Frame test runs 51564671829 and
    /// 51926469330: it was 75 % and 65 % back over a body at -2.1 and -2.3, as the frame at -0.7
    /// (-0.8) was skipped. After a longer pause, that body can be far turned.

    /// A tilt hides the 2D device as an angle does (`K3DFlip.offRest`), so it counts here too.

    /// Two frames wait for their commit: one more could take the last of the 3 drawables and hold
    /// the main thread, so the first frame near the front waits too.

    /// A normal turn: each frame's commit comes before the next frame. Every frame of a color turn
    /// is drawn, once: none is skipped and none is asked for again. This passed before the rule
    /// for frames near the front too (CLA-405), so such a turn draws the same frames as before.

    /// Inside a turn, and at rest, the gate works as before: such a frame waits for the commit.
}
