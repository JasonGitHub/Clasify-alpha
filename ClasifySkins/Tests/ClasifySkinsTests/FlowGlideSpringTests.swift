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

/// Flow glide 120: the glide on the clock starts, retargets and stops as SwiftUI's
/// `.animation(glide)` on the middle cover and on `resting` did; the strip's place at the clock's
/// time; the move clock's hold.
@MainActor @Suite struct FlowGlideClockTests {
    let letters = CoverFlowSpinSnapshotTests()

    func key(sel: Int, resting: Bool = true, strip: Bool = false) -> FlowGlideClock.Key {
        var s = AppState()
        s.top.sel = sel
        return FlowGlideClock.Key(s, sel: sel, middle: "album \(sel)", resting: resting, strip: strip)
    }

    @Test func aNewMiddleCoverGlidesFromTheDrawnPlaceAndARetargetKeepsTheSpeed() throws {
        let g = FlowGlideClock()
        g.drew(3)
        g.change(from: key(sel: 3), to: key(sel: 4), now: 10)
        let first = try #require(g.spring)
        #expect(first.pos(at: 10) == 3 && first.target == 4)
        // A fast second step 50 ms later: from the place and the speed then, as SwiftUI's spring.
        let place = first.pos(at: 10.05), speed = first.speed(at: 10.05)
        g.change(from: key(sel: 4), to: key(sel: 5), now: 10.05)
        let second = try #require(g.spring)
        #expect(abs(second.pos(at: 10.05) - place) < 1e-9 && abs(second.speed(at: 10.05) - speed) < 1e-9 && second.target == 5)
    }

    @Test func theLiftGlidesFromTheDrawnPlaceWithNoSpeed() throws {
        let g = FlowGlideClock()
        g.drew(6.4)
        g.change(from: key(sel: 6, resting: false), to: key(sel: 6), now: 2)
        let spring = try #require(g.spring)
        #expect(spring.pos(at: 2) == 6.4 && spring.speed(at: 2) == 0 && spring.target == 6)
    }

    @Test func aFollowOrAFingerHasNoGlide() {
        let g = FlowGlideClock()
        g.drew(3)
        g.change(from: key(sel: 3), to: key(sel: 4), now: 0)
        g.change(from: key(sel: 4), to: key(sel: 4, resting: false), now: 0.1)
        #expect(g.spring == nil)
    }

    /// CLA-247: the same middle cover at a new place moves there at once; CLA-343: a new strip too.
    @Test func aNewPlaceOfTheSameCoverOrANewStripHasNoGlide() {
        let g = FlowGlideClock()
        g.drew(3)
        g.change(from: key(sel: 3), to: key(sel: 4), now: 0)
        var moved = key(sel: 9)
        moved.middle = "album 4"
        g.change(from: key(sel: 4), to: moved, now: 0.1)
        #expect(g.spring == nil)
        g.drew(9)
        g.change(from: key(sel: 9), to: key(sel: 10), now: 1)
        g.change(from: key(sel: 10), to: key(sel: 10, strip: true), now: 1.1)
        #expect(g.spring == nil)
    }

    @Test func theGlideRestsAtItsRestTime() {
        let spring = CoverFlowSpring(at: 0, target: 5, now: 100)
        let end = FlowGlideClock.restTime(spring)
        #expect(spring.rests(at: end) && !spring.rests(at: end - 1.0 / 240) && end < 101.5)
    }

    @Test func theStripsPlaceAtTheClocksTime() {
        let (s, _) = letters.letterLibrary()
        var state = s
        state.top.sel = 7
        let glide = CoverFlowSpring(at: 6, target: 7, now: 50)
        let mid = PocketCoverFlow.clockedPlace(state, sel: 7, glide: glide, now: 50.1, dateOffset: 0, flowClock: nil)
        #expect(mid.source == .glide && abs(mid.pos - glide.pos(at: 50.1)) < 1e-12 && mid.pos > 6 && mid.pos < 7)
        let end = PocketCoverFlow.clockedPlace(state, sel: 7, glide: glide, now: 52, dateOffset: 0, flowClock: nil)
        #expect(end.pos == 7)
        let none = PocketCoverFlow.clockedPlace(state, sel: 7, glide: nil, now: 50.1, dateOffset: 0, flowClock: nil)
        #expect(none.pos == 7)
    }

    /// The strip's hold keeps the clock ticking apart from the moves: `finish` ends moves only, and
    /// a hold never moves the time.
    @Test func aHoldKeepsTheClockRunningApartFromTheMoves() {
        let d = MoveDriver()
        let begun = Count()
        d.onBegin = { begun.n += 1 }
        d.tick(at: 10)
        d.hold(until: 10.15)
        #expect(d.running && begun.n == 1 && d.now == 10)
        d.hold(until: 10.1)  // an earlier end changes nothing
        #expect(begun.n == 1)
        d.finish()
        #expect(d.running)
        d.tick(at: 10.2)
        #expect(!d.running)
    }
}
