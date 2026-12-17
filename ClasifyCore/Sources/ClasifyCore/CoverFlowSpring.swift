import Foundation

/// CLA-308 part 2 (plan 3, way 1): the Cover Flow glide as a closed form, so the letter strip and
/// the real strip can hand a moving place to each other with its speed. The same curve as the
/// built glide, `spring(response: 0.3, dampingFraction: 1)`: a critically damped spring, no
/// overshoot. A new target keeps the place and the speed of that moment, as SwiftUI's spring does
/// when a glide is retargeted. Times are seconds on one clock (the TimelineView's).
public struct CoverFlowSpring: Equatable, Sendable {
    /// The built glide's response (`CoverFlowStrip.glide`).
    public static let response = 0.3
    /// The spring's angular speed: 2 pi / response.
    public static var omega: Double { 2 * .pi / response }
    /// Closer than this to its target, and slower than `restSpeed`, the strip is at rest.
    public static let restGap = 0.0005
    public static let restSpeed = 0.01

    /// The place and the speed (places a second) at `start`, and where the spring goes.
    public private(set) var from: Double
    public private(set) var speed: Double
    public private(set) var target: Double
    public private(set) var start: Double
    /// CLA-370: this spring's response: the built glide's (`response`, 0.3) unless one is given
    /// (the wheel follow's 0.15 while the thumb is down, `WheelFollow.response`).
    public private(set) var response = CoverFlowSpring.response
    /// The angular speed of this spring: 2 pi / its response.
    var w: Double { 2 * .pi / response }

    public init(at pos: Double, speed: Double = 0, target: Double? = nil, now: Double, response: Double = CoverFlowSpring.response) {
        from = pos
        self.speed = speed
        self.target = target ?? pos
        start = now
        self.response = response
    }

    /// The place at time `t` (never before `start`).
    public func pos(at t: Double) -> Double {
        let dt = max(t - start, 0), w = self.w
        let gap = from - target
        return target + (gap + (speed + w * gap) * dt) * exp(-w * dt)
    }

    /// The speed at time `t`, places a second.
    public func speed(at t: Double) -> Double {
        let dt = max(t - start, 0), w = self.w
        let gap = from - target
        return (speed - w * (speed + w * gap) * dt) * exp(-w * dt)
    }

    /// A new target from time `now`: the spring goes on from its place and speed there.
    public mutating func retarget(_ to: Double, now: Double) {
        retarget(to, now: now, response: response)
    }

    /// CLA-370: a new target and a new response from time `now`, from the place and speed there.
    public mutating func retarget(_ to: Double, now: Double, response: Double) {
        guard to != target || response != self.response else { return }
        let pos = pos(at: now), v = speed(at: now)
        from = pos
        speed = v
        target = to
        start = now
        self.response = response
    }

    /// Moves the spring by `by` places with no change of speed (a hand-over between the two
    /// strips: the same picture at another place in the other strip's list).
    public mutating func shift(by: Double, now: Double) {
        let pos = pos(at: now), v = speed(at: now)
        from = pos + by
        speed = v
        target += by
        start = now
    }

    /// True when the strip has stopped on its target at `t`.
    public func rests(at t: Double) -> Bool {
        abs(pos(at: t) - target) <= Self.restGap && abs(speed(at: t)) <= Self.restSpeed
    }
}
