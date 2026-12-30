import Foundation
import Metal
import Testing

@testable import ClasifySkins

/// CLA-105 PR D: the input that takes the device apart on About, as the showroom trial
/// (design-review/round20/bt/show/index.html lines 66 to 78).
struct K3DApartInputTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }
    let t0 = Date(timeIntervalSinceReferenceDate: 1000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
    /// Dates round (`at(2.3)` is 2.2999999999999545 s): compare within 1e-6, and check a
    /// phase's end 1 µs after it.
    func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-6 }
    func after(_ s: Double) -> Date { at(s + 1e-6) }

    var onBack: K3DFlip {
        var flip = K3DFlip()
        flip.toggle(at: t0.addingTimeInterval(-5), screen: nil)
        return flip
    }

    /// The hold works only on the back, at rest, closed.

    /// Apart, a drag turns the device 0.5° per point (row 3, change 309) and tilts it 0.3° per point from the tilt
    /// at the press, up to 35° each way. The release leaves it where it is, still apart.

    /// Apart, a click with no move puts the device together and turns it to the front.

    /// While the device opens or closes, input waits; apart, it counts as apart.

    /// The warm-up frame at the hold's start does not count as apart: a closed frame after it
    /// does not free the prints. Its time goes to the log.
}
