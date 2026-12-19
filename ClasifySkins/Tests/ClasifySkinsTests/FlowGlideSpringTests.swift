import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Flow glide 120 (CTO-approved plan 19-12, gate P1): on the iPhone the Cover Flow glide takes its
/// place from the app's own 120 Hz clock with the closed form `CoverFlowSpring`, not SwiftUI's
/// `CoverFlowStrip.glide` animation. It must draw the same curve: SwiftUI's own spring, sampled,
/// within 0.25 pt on the Pro Max (one cover = 28.6 units x 1.304 = 37.3 pt).
@Suite struct FlowGlideSpringTests {
    /// 0.25 pt on the Pro Max, in covers.
    static let tolerance = 0.25 / (28.6 * 1.304)
    /// SwiftUI's spring of the built glide (`spring(response: 0.3, dampingFraction: 1)`).
    static let swiftUI = Spring(response: CoverFlowSpring.response, dampingRatio: 1)

    /// SwiftUI's place at `t` seconds after a start at `from` with `speed` (covers a second) to `to`.
    static func swiftUIPos(from: Double, speed: Double, to: Double, t: Double) -> Double {
        from + swiftUI.value(target: to - from, initialVelocity: speed, time: t)
    }

    static func swiftUISpeed(from: Double, speed: Double, to: Double, t: Double) -> Double {
        swiftUI.velocity(target: to - from, initialVelocity: speed, time: t)
    }

    static let times = stride(from: 0.0, through: 1.2, by: 1.0 / 240).map { $0 }

    @Test(arguments: [1.0, 5.0, 40.0])
    func aGlideFromRestIsSwiftUIsSpring(covers: Double) {
        let spring = CoverFlowSpring(at: 0, target: covers, now: 0)
        for t in Self.times {
            let gap = abs(spring.pos(at: t) - Self.swiftUIPos(from: 0, speed: 0, to: covers, t: t))
            #expect(gap <= Self.tolerance, "\(covers) covers at \(t) s: off by \(gap) covers")
        }
    }

    /// Fast steps: each new middle cover retargets the glide from its place and speed then.
    @Test(arguments: [[0.08], [0.15], [0.05, 0.1, 0.15]])
    func aRetargetKeepsPlaceAndSpeedAsSwiftUIs(stepsAt: [Double]) {
        var spring = CoverFlowSpring(at: 0, target: 1, now: 0)
        // SwiftUI's side, piece by piece: each piece starts where the last one is at the step.
        var from = 0.0, speed = 0.0, to = 1.0, start = 0.0
        var steps = stepsAt
        for t in Self.times {
            if let next = steps.first, t >= next {
                steps.removeFirst()
                let place = Self.swiftUIPos(from: from, speed: speed, to: to, t: next - start)
                speed = Self.swiftUISpeed(from: from, speed: speed, to: to, t: next - start)
                from = place
                to += 1
                start = next
                spring.retarget(to, now: next)
            }
            let gap = abs(spring.pos(at: t) - Self.swiftUIPos(from: from, speed: speed, to: to, t: t - start))
            #expect(gap <= Self.tolerance, "steps \(stepsAt) at \(t) s: off by \(gap) covers")
        }
    }
}
