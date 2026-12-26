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

    /// A view that last drew the body with its shadow at `drawn` degrees, in a transaction that has
    /// not committed yet. Then a frame at `angle` is asked for. Returns whether the gate skipped it.
    private func skips(drawn: Double, angle: Double, body: K3DBody = .classic) throws -> Bool {
        let renderer = try #require(K3DRenderer.renderer(for: body))
        let view = K3DLayerView(), center = CGPoint(x: 444, y: 511.5)
        view.shape = body
        view.frame = NSRect(x: 0, y: 0, width: 888, height: 1018)
        view.drawnShows = (body: true, shadow: true)
        view.drawnPlace = (center, view.bounds.size)
        view.drawnAngle = drawn
        view.presentedInTransaction()
        _ = renderer.draw(in: view, pose: K3DPose(angle: angle, black: false, tint: body.tint, shadow: true), center: center)
        return view.presentGate.redraw
    }

    @Test(.enabled(if: hasMetal)) func theFrameThatEndsATurnIsNeverSkipped() throws {
        #expect(try !skips(drawn: -31.7, angle: 0))
    }

    @Test(.enabled(if: hasMetal)) func theNanosLastFrameIsNeverSkipped() throws {
        #expect(try !skips(drawn: -31.7, angle: 0, body: .nano))
    }

    /// Inside a turn, and at rest, the gate works as before: such a frame waits for the commit.
    @Test(.enabled(if: hasMetal), arguments: [(-50.0, -31.7), (20.0, 35.0), (0.0, 0.0)])
    func anyOtherFrameStillWaits(drawn: Double, angle: Double) throws {
        #expect(try skips(drawn: drawn, angle: angle))
    }
}
