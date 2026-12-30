import Foundation
import Testing

@testable import ClasifySkins

/// CLA-196 (frame test on #709 and #710: switch 9 BODY_NEW_EARLY): a Body pick after 90° of a
/// Body spin starts the next spin as this turn ends; a pick after the turn ended starts it now,
/// in the same update (`due`), so no frame shows the new body at rest before its spin.
struct K3DNextSpinTests {
    static let ends = Date(timeIntervalSinceReferenceDate: 1_000)
    static let fade = K3DFlip.spinFade


}
