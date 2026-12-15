import Foundation

/// CLA-306 (Jason 09:20 JST 12-15, "Send it" on the mock): a finger on the iPhone's Cover Flow
/// strip. The covers follow the finger; a slow lift snaps to the nearest cover; a flick
/// coasts and slows down, then snaps. Places are in covers: 0 is the first album, and a
/// place between two whole numbers is a strip between two covers. Speeds are in covers per
/// second, + toward the last album. Times are seconds. Plain math, so the tests need no clock.
public enum CoverFlowSwipe {
    /// Under this speed a lift snaps, and a coast ends (the mock: 2.2 covers/s).
    public static let snapSpeed = 2.2
    /// A snap goes to the cover nearest to where the strip would be this long later.
    public static let snapLead = 0.12
    /// A coast keeps this part of its speed after each second (exponential).
    public static let decay = 0.04
    /// The ease from the coast's last place to its cover.
    public static let settle = 0.2

    /// The strip's place while a finger drags it: `start` moved by `travel` covers against the
    /// finger (a finger to the right brings the covers on the left in), kept between the ends.
    public static func pos(start: Double, travel: Double, count: Int) -> Double {
        clamp(start - travel, count)
    }

    /// The cover that a snap from `pos` at `velocity` comes to.
    public static func snapTarget(pos: Double, velocity: Double, count: Int) -> Int {
        Int(clamp((pos + velocity * snapLead).rounded(), count))
    }

    /// What a lift does: a snap to a cover, or a coast.
    public enum Release: Equatable, Sendable {
        case snap(Int)
        case coast(Coast)
    }

    public static func release(pos: Double, velocity: Double, count: Int) -> Release {
        guard count > 1, abs(velocity) >= snapSpeed else { return .snap(snapTarget(pos: pos, velocity: velocity, count: count)) }
        let coast = Coast(from: clamp(pos, count), velocity: velocity, count: count)
        // A flick toward an end the strip is already at moves nothing.
        if coast.duration == 0 { return .snap(coast.target) }
        return .coast(coast)
    }

    static func clamp(_ pos: Double, _ count: Int) -> Double {
        min(max(pos, 0), Double(max(count - 1, 0)))
    }
}

/// A flick's coast: the speed falls by `decay` per second until it is under `snapSpeed`, or
/// the strip reaches an end; then it eases to `target` in `settle` seconds.
public struct Coast: Equatable, Sendable {
    public let from: Double
    public let velocity: Double
    /// The cover where it stops.
    public let target: Int
    /// When the coast part ends (the speed is under `snapSpeed`, or an end is reached).
    public let glideEnd: Double
    /// Where the coast part ends.
    public let glideTo: Double
    /// The whole time, the ease included.
    public let duration: Double

    public init(from: Double, velocity: Double, count: Int) {
        self.from = from
        self.velocity = velocity
        let k = log(CoverFlowSwipe.decay)
        let last = Double(max(count - 1, 0))
        // The time when the speed falls to `snapSpeed`.
        var end = abs(velocity) > CoverFlowSwipe.snapSpeed ? log(CoverFlowSwipe.snapSpeed / abs(velocity)) / k : 0
        var to = from + velocity * (exp(k * end) - 1) / k
        var target: Int
        if to <= 0 || to >= last {
            // It reaches an end before it slows down: it stops there.
            let edge = to <= 0 ? 0 : last
            end = Self.time(to: edge, from: from, velocity: velocity) ?? end
            to = edge
            target = Int(edge)
        } else {
            let speed = velocity > 0 ? CoverFlowSwipe.snapSpeed : -CoverFlowSwipe.snapSpeed
            target = CoverFlowSwipe.snapTarget(pos: to, velocity: speed, count: count)
        }
        glideEnd = end
        glideTo = to
        self.target = target
        duration = end + (abs(Double(target) - to) > 0.0001 ? CoverFlowSwipe.settle : 0)
    }

    /// The time when the coast part reaches `place`, or nil when it never does.
    static func time(to place: Double, from: Double, velocity: Double) -> Double? {
        let k = log(CoverFlowSwipe.decay)
        guard velocity != 0 else { return nil }
        let left = 1 + (place - from) * k / velocity  // = decay^t
        guard left > 0, left <= 1 else { return nil }
        return log(left) / k
    }

    /// The strip's place `t` seconds after the lift.
    public func pos(at t: Double) -> Double {
        if t <= 0 { return from }
        if t < glideEnd {
            let k = log(CoverFlowSwipe.decay)
            return from + velocity * (exp(k * t) - 1) / k
        }
        let s = min(1, (t - glideEnd) / CoverFlowSwipe.settle)
        let ease = 1 - pow(1 - s, 3)  // ease out
        return glideTo + (Double(target) - glideTo) * ease
    }

    /// The times when a new cover comes to the middle (the strip's place passes a half), each
    /// with that cover, in order. The last one is `target` unless the coast starts on it.
    public var crossings: [(time: Double, cover: Int)] {
        let start = Int(from.rounded())
        guard target != start else { return [] }
        let way = target > start ? 1 : -1
        var list: [(time: Double, cover: Int)] = []
        var cover = start
        while cover != target {
            cover += way
            let half = Double(cover) - 0.5 * Double(way)
            let glide = Self.time(to: half, from: from, velocity: velocity).flatMap { $0 <= glideEnd ? $0 : nil }
            let time = glide ?? settleTime(half)
            list.append((min(time, duration), cover))
        }
        return list
    }

    /// The time in the ease when it passes `half`.
    private func settleTime(_ half: Double) -> Double {
        let span = Double(target) - glideTo
        guard abs(span) > 0.0001 else { return glideEnd }
        let ease = min(1, max(0, (half - glideTo) / span))
        let s = 1 - pow(1 - ease, 1.0 / 3)
        return glideEnd + s * CoverFlowSwipe.settle
    }
}

/// CLA-306: what the finger does to the Cover Flow strip now (`AppState.flowGesture`).
public enum FlowGesture: Equatable, Sendable {
    /// A finger drags it: from `start`, `travel` covers (`CoverFlowSwipe.pos`).
    case drag(start: Double, travel: Double)
    /// A flick coasts since `at` (the reducer's clock); `token` names its steps.
    case coast(Coast, at: Double, token: Int)
}

extension AppState {
    /// CLA-306: the strip takes a finger: the phone's Cover Flow shows (not its song panel) with
    /// its covers read.
    var flowTakes: Bool {
        features.coverFlowSwipe && top.screen == .coverFlow && !top.loading && !top.error
    }

    /// CLA-306: a flick coasts: the skin draws the strip frame by frame.
    public var flowCoasting: Bool {
        if case .coast? = flowGesture { true } else { false }
    }

    /// CLA-306: where the strip shows at `now` while a finger drags it or it coasts; nil when
    /// it rests on the middle cover (`sel`).
    public func flowShownPos(at now: Double) -> Double? {
        switch flowGesture {
        case .drag(let start, let travel): CoverFlowSwipe.pos(start: start, travel: travel, count: coverFlowAlbums.count)
        case .coast(let coast, let at, _): coast.pos(at: now - at)
        case nil: nil
        }
    }
}

extension Action {
    /// CLA-306: the finger's own actions on the Cover Flow strip.
    public var isFlow: Bool {
        switch self {
        case .flowDrag, .flowLift, .flowTap, .flowStep: true
        default: false
        }
    }
}
