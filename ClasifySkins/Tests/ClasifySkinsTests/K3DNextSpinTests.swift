import Foundation
import Testing

@testable import ClasifySkins

/// CLA-196 (frame test on #709 and #710: switch 9 BODY_NEW_EARLY): a Body pick after 90° of a
/// Body spin starts the next spin as this turn ends; a pick after the turn ended starts it now,
/// in the same update (`due`), so no frame shows the new body at rest before its spin.
@Suite(.timed) struct K3DNextSpinTests {
    static let ends = Date(timeIntervalSinceReferenceDate: 1_000)
    static let fade = K3DFlip.spinFade

    @Test func aPickBeforeTheTurnEndsWaitsForIt() {
        let now = Self.ends.addingTimeInterval(-Self.fade - 0.1)
        let next = K3DFlip.nextSpin(after: Self.ends, fade: Self.fade, now: now)
        #expect(next.turnEnds == Self.ends.addingTimeInterval(-Self.fade))
        #expect(next.start == Self.ends.addingTimeInterval(-2 * Self.fade))
        #expect(!next.due)
    }

    @Test func aPickInTheEndFadeStartsNowAtItsTurnStart() {
        for late in [0.0, 0.05, Self.fade, Self.fade + 0.2] {  // in the end fade, at the end, after it
            let now = Self.ends.addingTimeInterval(-Self.fade + late)
            let next = K3DFlip.nextSpin(after: Self.ends, fade: Self.fade, now: now)
            #expect(next.turnEnds == now, "\(late)")
            #expect(next.start == now.addingTimeInterval(-Self.fade), "\(late)")
            #expect(next.due, "\(late)")
        }
    }
}
