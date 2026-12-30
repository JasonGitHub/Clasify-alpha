import Foundation
import Testing

@testable import ClasifySkins

/// CLA-105 PR C: the take-apart script, as the showroom trial Jason approved
/// (design-review/round20/bt/show/index.html `open` and `close`, with mock K.3D.8 `explode`).
struct K3DApartScriptTests {
    let t0 = Date(timeIntervalSinceReferenceDate: 1000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
    /// Dates round: `at(2.3)` is 2.2999999999999545 s after `t0`. Values are compared within
    /// 1e-6, and a phase's end is checked 1 µs after it.
    func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-6 }
    func after(_ s: Double) -> Date { at(s + 1e-6) }

    /// The device resting on the back, as the take-apart starts there.
    var onBack: K3DFlip {
        var flip = K3DFlip()
        flip.toggle(at: t0.addingTimeInterval(-5), screen: nil)
        return flip
    }

    /// Opening: a turn from 180° to 305° and a tilt to 20° in 0.7 s (quad in-out), with the
    /// parts closed; then the parts move apart in 1.6 s (cubic in-out) at 305°.

    /// The opening starts from the angle now as 0° to 360°: from -180° it is the same turn.

    /// CLA-157: opening turns the short way to the 305° pose, at most 180°, in the same 0.7 s
    /// with the same 20° tilt. From the front it goes to -55°, not +305°.

    /// CLA-157: from the front, closing turns back from -55° to 0° (the short way).

    /// While it opens and apart, only the 3D parts show: no 2D device, not at rest on the front.

    /// Closing: the parts move together in 1.6 s where the device is (after a look-around drag),
    /// then it turns to the front by the short way and levels out in 0.6 s. Only then it rests on
    /// the front and the 2D device shows.

    /// The short way: from 305° the turn to the front goes through 330°, as -55° to 0°.

    /// Input while the script runs changes nothing (the trial's `busy`).

    /// A drag of the open device keeps it open.
}
