import Foundation
import Testing

@testable import ClasifySkins

/// CLA-138 (build 327: one empty frame as a Cmd turn starts): the 3D body must be on screen
/// under the opaque 2D device for some frames before the 2D device goes, as in a color spin.
@MainActor struct K3DCmdStartTests {
    let t0 = Date(timeIntervalSinceReferenceDate: 1000)

    /// One 60 fps frame: the 2D device's opacity (the Metal view is ready) and whether the
    /// Metal view is at full opacity, as `K3DFlipView` shows them.
    struct Frame { let shown: Double, visible: Bool, angle: Double }

    func frame(_ flip: K3DFlip, at time: Date) -> Frame {
        let shown = flip.flatOpacity(at: time)
        return Frame(shown: shown, visible: flip.bodyShows(shown: shown), angle: flip.angle(at: time))
    }

    /// A fast swipe from the resting front, one event per frame of 20 points (10°).

    /// At rest on the front, and on every timed path, the Metal view is visible only when the
    /// 2D device is below 1, as before: the reduce-motion swap and the turn back at Cmd up.

    /// Jason's recording 13:10 JST 12-04 (one frame with only the shadow after a second pick):
    /// a color spin keeps the Metal view at full opacity from its first frame to its end, under
    /// the opaque 2D device too, so a frame that jumps past 2° finds the body on screen.
}
