import CoreGraphics
import Foundation
import SwiftUI
import Testing
import simd

@testable import ClasifySkins

/// Card BT row 2 (CLA-118): the About showroom, checked against the trial page's row 2.
@MainActor struct K3DShowroomTests {
    let t0 = Date(timeIntervalSinceReferenceDate: 1000)
    /// At rest on the back: a turn to it that ended 1 s before `t0`.
    var back: K3DFlip { K3DFlip().go(to: 180, time: K3DFlip.turnOver, soft: true, at: t0.addingTimeInterval(-1)) }

    /// A drag of `dx`, `dy` points from the resting front, released at `t0`.
    func released(_ dx: Double, _ dy: Double = 0, from flip: K3DFlip = K3DFlip(), reduceMotion: Bool = false) -> K3DFlip {
        var drag = K3DShowroom(flip: flip, at: t0)
        let held = drag.changed(CGSize(width: dx, height: dy), flip: flip)
        return drag.ended(flip: held, reduceMotion: reduceMotion, at: t0)
    }


    /// Changes 309 and 310 (row 3): 0.5° per point of horizontal travel, 0.3° tilt per point of
    /// vertical travel, clamped to ±35°. The 2D device does not show while the drag holds it.

    /// A press that travels 4 points or less is a click.

    /// Change 304: a click turns the device over in 0.8 s; a click on the back turns it to the front.

    /// Change 305: 20° or more goes on to the next side in 0.8 s; less goes back in 0.4 s.

    /// Change 306 (trial `go(.., .8, true)`): ease-out to 3° past the side over 75 % of the time,
    /// then a quad in-out back over 25 %.

    /// Change 307: the tilt levels out in the first half of the turn after the release.

    /// Change 301: on the back, MENU turns the device to the front with the same landing; on the
    /// front it does nothing.

    /// Change 302: with Reduce Motion the side changes with a 0.2 s crossfade, and no turn.

    /// Change 297: 16° and back in 0.9 s, a sine bump on a quad in-out. The 2D device hands
    /// over within 2° of the front (CLA-119). 386: it turns the way a right-to-left drag does.

    /// CLA-163, card CE.1 (393): the turn hint's nudge is the same bump in 1.6 s.

    /// CLA-119: the 2D device hands over within 2° of the front, by angle. The turn-over that
    /// lands on the front swings 3° past it first: the 2D device waits for the landing.

    /// Change 296: the case takes the drag; the screen and the wheel keep their jobs.

    /// Change 307: the tilt is a pitch about the x axis (k3d_src3.js `draw`); at 0 the matrix
    /// is the turn alone.
}
