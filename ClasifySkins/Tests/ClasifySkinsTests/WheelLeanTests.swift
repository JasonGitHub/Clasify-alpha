import CoreGraphics
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-249: the iPhone wheel's tilt and press spot grow with k, the finger's distance from the
/// middle over the wheel's radius.
@Suite @MainActor struct WheelLeanTests {
    let side: CGFloat = 308
    var r: CGFloat { side / 2 }

    func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.0001 }





    /// Wheel band (12-18): the turn shade sits clamp(0.5 x reach, .30, .42) of the wheel's width
    /// out, toward the finger: .42 near the rim, between at mid ring, .30 near the center button.

    /// The distance eases with a 70 ms time constant; a turn starts at the finger's distance.

    /// The shade follows the finger around the wheel in the same frame: a fast turn (170 degrees
    /// a second, an event every 8.3 ms at 120 Hz) through the wheel's own steps, with no
    /// animation while the turn goes on, so the shade's angle is the finger's at every event.
    /// Today: `Flat.follow`, a linear 80 ms animation started again on each event, so the shade
    /// trailed by about 7 to 12 degrees at that speed (code reading: ~40 ms if SwiftUI adds the
    /// restarted animations, ~72 ms if each restarts from where the last one is).


    /// CLA-249: one firm tap per touch. UIKit's touch-down and the drag's first event both ask;
    /// the first that comes on the ring or the center gives it, the rest of the touch does not.

    /// CLA-252: the taps of one touch, from the same rules the wheel uses: the firm tap at the
    /// touch, the lighter tap at the real lift, press or turn. `lifts` counts the lift calls
    /// (UIKit's lift and the drag's end both ask).
    func taps(start: ClickWheel.Zone?, lifts: Int = 2) -> [String] {
        var taps: [String] = [], given = false
        let felt = ClickWheel.feelsDown(start, felt: false)
        if felt { taps.append("down") }
        for _ in 0..<lifts where ClickWheel.upAtLift(felt: felt, given: given) {
            given = true
            taps.append("up")
        }
        return taps
    }

}
