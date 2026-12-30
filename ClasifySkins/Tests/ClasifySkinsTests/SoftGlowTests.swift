import CoreGraphics
import Foundation
import Testing

@testable import ClasifySkins

/// First run version 2: the glow rules (spec "Rules for every glow and soft edge").
@Suite struct SoftGlowTests {


    /// The fit keeps the mock's glow: after the cut, the peak and the half-height width are the
    /// uncut glow's, and the tail reaches 0 where the uncut glow is still at the cut.


    /// The center hint's light (spec section 3) as an example: every pixel within 1 level of the
    /// smooth curve; 0 from where the curve is 0; the ring-averaged profile has no step above 1
    /// level (4x contrast: no ring); alpha never under a color (premultiplied).
}
