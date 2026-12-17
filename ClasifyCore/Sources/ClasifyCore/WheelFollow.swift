import Foundation

/// CLA-370 (Jason "ok" 23:51 JST 12-17, Designer 2's mock "New"): on the iPhone's Cover Flow the
/// strip follows the thumb on the wheel. A turn moves the strip by a part of a cover (24 degrees
/// = one cover), and the strip can rest between two covers for as long as the thumb holds. The
/// middle cover (`sel`) is the cover nearest to that place: it changes when the place passes a
/// half (the first after 12 degrees, then each 24), with the wheel's click and tap. At the lift
/// the strip glides to the middle cover with the built glide, from its place and speed.
///
/// The big letter still needs one full circle (CLA-369): the turn's own 24-degree steps count,
/// as the wheel's steps do, so it comes at 360 degrees. While it shows, each 24 degrees is a
/// letter step, as built; after it, the strip follows again from the cover it landed on.
///
/// Places are in covers (0 is the first album); times are the reducer's clock. Plain data: the
/// reducer moves it (`applyWheelFollow`) and the skin draws `AppState.wheelShownPos(at:)`.
public struct WheelFollow: Equatable, Sendable {
    /// One cover per this many degrees of the turn (`ClickWheel.detent`).
    public static let degreesPerCover = 24.0
    /// The spring toward the turn's place while the thumb is down (the spec's 0.15, damping 1).
    public static let response = 0.15
    /// The middle cover changes only when the place is this far past the half, so a thumb that
    /// wobbles on a half clicks once, not on each wobble (CTO on the plan): 1.2 degrees.
    public static let hysteresis = 0.05
    /// A hold of the thumb longer than this between two covers counts as a rest (the log).
    public static let restTime = 0.25

    /// Where the turn puts the strip: a place between 0 and the last album, a part of a cover too.
    public internal(set) var place: Double
    /// The drawn strip: a spring toward `place` (0.15 while the thumb is down, then the built 0.3).
    public internal(set) var spring: CoverFlowSpring
    /// When the thumb lifted (the glide to the middle cover runs); nil while it is down.
    public internal(set) var liftedAt: Double?
    /// The strip rests where the thumb holds it: the skin draws no frames until the next turn.
    public internal(set) var still = false
    /// The turn's angle at the last action, in degrees since the turn started.
    var turned = 0.0
    /// Degrees since the last 24-degree step, between -24 and 24 (as `ClickWheel`'s `turned`).
    var detent = 0.0
    /// The play log's counts (`line`).
    var log: Log

    /// The play log's counts of one follow: counts and numbers only.
    struct Log: Equatable, Sendable {
        var startedAt: Double
        var degrees = 0.0
        var covers = 0
        var rests = 0
        var longestRest = 0.0
        var atEnd = 0
        var letters = 0
        var liftGap = 0.0
        var movedAt: Double
        var wasAtEnd = false
    }

    init(at sel: Int, now: Double, spring old: CoverFlowSpring? = nil) {
        place = Double(sel)
        var spring = old ?? CoverFlowSpring(at: Double(sel), now: now, response: Self.response)
        spring.retarget(Double(sel), now: now, response: Self.response)
        self.spring = spring
        log = Log(startedAt: now, movedAt: now)
    }

    /// The middle cover for `place`, from the middle cover `sel` before: the nearest cover, once
    /// the place is past the half by `hysteresis`.
    static func middle(_ place: Double, from sel: Int) -> Int {
        let near = Int(place.rounded())
        return near != sel && abs(place - Double(sel)) > 0.5 + hysteresis ? near : sel
    }

    /// When the thumb's hold between two covers began, if it held longer than `restTime` (the log).
    func restStart(now: Double) -> Double? {
        now - log.movedAt > Self.restTime && abs(place - place.rounded()) > 0.1 ? log.movedAt : nil
    }

    /// The play log line of this follow, written when it ends.
    func line(now: Double) -> String {
        "wheel follow: turned \(Int(log.degrees.rounded()))°, covers \(log.covers), rests \(log.rests), "
            + "longest rest \(String(format: "%.1f", log.longestRest)) s, at end \(log.atEnd), letter \(log.letters), "
            + "lift gap \(String(format: "%.2f", log.liftGap)), \(String(format: "%.2f", max(now - log.startedAt, 0))) s"
    }
}

extension AppState {
    /// CLA-370: the thumb's follow on the phone's Cover Flow; nil when the strip is not followed.
    /// In the heap box, so `AppState` does not grow.
    public internal(set) var wheelFollow: WheelFollow? {
        get { flowBox.value.follow }
        set { flowBox.value.follow = newValue }
    }

    /// CLA-370: the wheel moves Cover Flow's strip by a part of a cover: the phone's Cover Flow
    /// shows (not its song panel), with its covers read. The skin then sends `.wheelFollow` in
    /// place of `.wheel` (and the built steps with Reduce Motion on).
    public var wheelFollows: Bool {
        features.coverFlowFollow && top.screen == .coverFlow && !top.loading && !top.error && !coverFlowAlbums.isEmpty
    }

    /// CLA-370: where the strip shows at `now` while the thumb follows it or it glides after the
    /// lift; nil when it rests on the middle cover (`sel`). While the big letter shows, the real
    /// strip under the letter strip glides to the middle cover.
    public func wheelShownPos(at now: Double) -> Double? {
        guard let f = wheelFollow else { return nil }
        if f.still || f.spring.rests(at: now) { return f.spring.target }
        return f.spring.pos(at: now)
    }

    /// CLA-370: a `.tick` has work: the lift's glide came to rest (the follow ends), or the
    /// strip came to rest under a still thumb (the skin stops drawing frames).
    func wheelFollowDue(at now: Double) -> Bool {
        guard let f = wheelFollow, !f.still else { return false }
        return f.spring.rests(at: now)
    }
}

extension Action {
    /// CLA-370: the thumb's follow on Cover Flow.
    public var isWheelFollow: Bool {
        switch self {
        case .wheelFollow, .wheelFollowEnd: true
        default: false
        }
    }
}
