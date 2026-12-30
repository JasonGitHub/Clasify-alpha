import Foundation
import Testing

@testable import ClasifySkins

/// CLA-130 (card BT row 4, changes 351-354): Cmd + a two-finger swipe turns the 3D device.
@MainActor struct K3DTurnTests {
    let t0 = Date(timeIntervalSinceReferenceDate: 1000)

    /// Change 351: 0.5° per point across, 0.3° tilt per point up and down, at most 35°.

    /// Build 308: from the resting front, the first 0.05 s hold at the front, where the 2D device
    /// covers the 3D body while the window grows its room. Then the device turns by all of it.

    /// Change 352: with no more swipe events, the device stays at its angle.

    /// Change 353: Cmd up turns the device 0.8 s to the nearest front, the short way.

    /// Change 353 with Reduce Motion: the side change is the 302 swap, as in the About drag.

    /// Cmd up on the resting front changes nothing.

    /// Change 354: a pinch out past 0.15 opens the device, a pinch in past it closes it.

    /// Change 354: Cmd up on the open device closes it.

    /// The device takes no swipe or pinch during an arrival, a color spin or the apart script.
}

/// CLA-130: which events turn the device, and when Cmd up ends the turn.
struct K3DTurnGestureTests {

    /// Build 317: the Cmd up went to another app. Cmd seen up by the poll ends the turn.

    /// Build 317: with the fingers down, Cmd seen up ends the turn at the lift, as Cmd up does.

    /// Build 317: Cmd seen up, then down again with the fingers down: the lift keeps the turn.

    /// Build 317: a wheel or pinch turn whose Cmd up was lost ends at the next event without Cmd.

    /// 352 and 353: lifted fingers keep the turn; Cmd up then ends it at once.

    /// 352: Cmd up during a flick: the glide turns on, then the turn ends.

    /// Cmd up with the fingers down ends the turn at the lift; its glide goes nowhere.

    /// Cmd up after the lift, before the glide's first event: the glide still goes nowhere.

    /// Cmd up and down again during the swipe: the turn goes on after the lift.

    /// The CTO's safety exit: the app or the window goes to the back during a turn.

}
