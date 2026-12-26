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

    @Test(.enabled(if: hasMetal)) func theFrameThatEndsATurnIsNeverSkipped() throws {
        #expect(try !skips(drawn: -31.7, angle: 0))
    }

    @Test(.enabled(if: hasMetal)) func theNanosLastFrameIsNeverSkipped() throws {
        #expect(try !skips(drawn: -31.7, angle: 0, body: .nano))
    }

    /// The 2D device starts to come back at 2 degrees, not at 0. Frame test runs 51564671829 and
    /// 51926469330: it was 75 % and 65 % back over a body at -2.1 and -2.3, as the frame at -0.7
    /// (-0.8) was skipped. After a longer pause, that body can be far turned.
    @Test(.enabled(if: hasMetal), arguments: [(-31.7, -1.0), (-2.3, -0.8), (31.7, 1.9)])
    func theFirstFrameNearTheFrontIsNeverSkipped(drawn: Double, angle: Double) throws {
        #expect(try !skips(drawn: drawn, angle: angle))
    }

    /// A tilt hides the 2D device as an angle does (`K3DFlip.offRest`), so it counts here too.
    @Test(.enabled(if: hasMetal)) func aTiltThatGoesBackToTheFrontIsNeverSkipped() throws {
        let renderer = try #require(K3DRenderer.shared), center = CGPoint(x: 444, y: 511.5)
        let view = lastDrawn(at: 0, center: center)
        view.drawnTilt = 20
        view.presentedInTransaction()
        _ = renderer.draw(in: view, pose: K3DPose(angle: 0, tilt: 1, black: false, shadow: true), center: center)
        #expect(!view.presentGate.redraw)
    }

    /// Two frames wait for their commit: one more could take the last of the 3 drawables and hold
    /// the main thread, so the first frame near the front waits too.
    @Test(.enabled(if: hasMetal)) func withTwoFramesWaitingTheFrameNearTheFrontWaits() throws {
        #expect(try skips(drawn: -31.7, angle: -1, waiting: 2))
    }

    /// A normal turn: each frame's commit comes before the next frame. Every frame of a color turn
    /// is drawn, once: none is skipped and none is asked for again. This passed before the rule
    /// for frames near the front too (CLA-405), so such a turn draws the same frames as before.
    @Test(.enabled(if: hasMetal)) func aNormalTurnDrawsEachFrameOnce() throws {
        let renderer = try #require(K3DRenderer.shared), center = CGPoint(x: 444, y: 511.5)
        let view = lastDrawn(at: 0, center: center)
        var asked: [Double] = [], drawn: [Double] = []
        for frame in 0...30 {  // 0.5 s at 60 frames a second, as `K3DFlip.spinSettings`
            let turn = 180 * K3DFlip.quad(Double(frame) / 30), angle = turn < 90 ? turn : turn - 180
            asked.append(angle)
            let before = view.presentGate
            _ = renderer.draw(in: view, pose: K3DPose(angle: angle, black: false, shadow: true), center: center)
            #expect(before.pending == nil)
            if !view.presentGate.redraw { drawn.append(angle) }
            view.drawnAngle = angle  // also where the test's view gets no drawable
            if let number = view.presentGate.pending { view.presentCommitted(number, via: "test") }
        }
        #expect(drawn == asked)
        #expect(asked.contains { $0 != 0 && abs($0) < 2 }, "the turn has frames near the front")
    }

    /// Inside a turn, and at rest, the gate works as before: such a frame waits for the commit.
    @Test(.enabled(if: hasMetal), arguments: [(-50.0, -31.7), (20.0, 35.0), (0.0, 0.0), (-1.0, -0.5), (-31.7, -2.1)])
    func anyOtherFrameStillWaits(drawn: Double, angle: Double) throws {
        #expect(try skips(drawn: drawn, angle: angle))
    }
}
