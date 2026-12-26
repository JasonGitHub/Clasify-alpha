import Foundation

/// Jason 👍 11:27 JST 12-19 (log only, no behavior change): on build 135 the wheel's taps fall
/// behind the clicks in a fast spin, and after 10-20 s of fast back-and-forth spinning the taps
/// stop while the clicks go on. The cause is not known. This counts each touch of the wheel
/// (`down` to `lift`) and gives one play log line at the lift, and one when the app changes
/// phase. Suspects it can prove or kill (forum reports, not Apple docs): iOS drops taps above
/// about 32 a second; the haptic engine fails after about 15 s of nonstop taps. It sees only
/// what the app asks for: a tap that iOS drops still counts as played here.
/// Times are seconds on one clock (the phone gives its uptime). Counts only, no names.
public struct HapticsTurnLog: Sendable {
    /// A pause this long between played taps ends a run of nonstop taps.
    static let pause = 0.5

    private var inTouch = false
    private var downAt = 0.0
    private var steps = 0, clicks = 0, asked = 0, played = 0, skipped = 0
    private var lastStep: Double?
    private var fastestGap: Double?
    /// The played taps' times in this touch, for the taps per second.
    private var tapTimes: [Double] = []
    /// Taps played while no finger was on the wheel (a Cover Flow coast), since the last line.
    private var outside = 0
    /// The run of nonstop taps: its first and last tap, across touches.
    private var runStart: Double?
    private var runLast: Double?
    private var sinceStart = 0, sinceActive = 0

    public init() {}

    /// A finger touches the wheel.
    public mutating func down(at t: Double) {
        inTouch = true
        downAt = t
        (steps, clicks, asked, played, skipped) = (0, 0, 0, 0, 0)
        lastStep = nil
        fastestGap = nil
        tapTimes = []
    }

    /// A wheel step (or a Cover Flow tick) that moved something; `clicked` when the click played.
    public mutating func step(at t: Double, clicked: Bool) {
        guard inTouch else { return }
        steps += 1
        if clicked { clicks += 1 }
        if let lastStep { fastestGap = min(fastestGap ?? .infinity, t - lastStep) }
        lastStep = t
    }

    /// A step's tap the app asked for: played, or skipped because the last one was too near.
    public mutating func tap(at t: Double, played didPlay: Bool) {
        guard didPlay else { if inTouch { asked += 1; skipped += 1 }; return }
        sinceStart += 1
        sinceActive += 1
        if let last = runLast, t - last < Self.pause { runLast = t } else { (runStart, runLast) = (t, t) }
        guard inTouch else { outside += 1; return }
        asked += 1
        played += 1
        tapTimes.append(t)
    }

    /// The finger lifts: the touch's line, or nil when it moved nothing (a press).
    public mutating func lift(at t: Double, level: HapticsLevel, uptime: Double) -> String? {
        guard inTouch else { return nil }
        inTouch = false
        guard steps > 0 else { return nil }
        let gap = fastestGap.map { "\(Int(($0 * 1000).rounded())) ms" } ?? "-"
        let line = "haptics turn: level \(level.rawValue), steps \(steps), clicks \(clicks), taps asked \(asked), played \(played), skipped by gap \(skipped), fastest step gap \(gap), generator \(Self.generator(level)), most taps in 1 s \(mostInOneSecond()), seconds over 30 taps \(secondsOver30()), nonstop taps \(nonstop()), outside a touch \(outside), app up \(Int(uptime)) s"
        outside = 0
        return line
    }

    /// The app's phase changed: "active" starts the count since active again.
    public mutating func phase(_ name: String, at t: Double, level: HapticsLevel, firmerMade: Bool, uptime: Double) -> String {
        if name == "active" { sinceActive = 0 }
        return "haptics app: \(name), level \(level.rawValue), taps since start \(sinceStart), since active \(sinceActive), nonstop taps \(nonstop()), firmer generators made \(LogText.yesNo(firmerMade)), app up \(Int(uptime)) s"
    }

    /// The generator the step's tap uses at `level` (`HapticFeel`).
    public static func generator(_ level: HapticsLevel) -> String {
        switch HapticFeel.feel(.tick, at: level) {
        case nil: "none"
        case .selection: "selection"
        case .impact(let style, _): "\(style)"
        }
    }

    private func nonstop() -> String {
        String(format: "%.2f s", (runLast ?? 0) - (runStart ?? 0))
    }

    /// The most played taps in any 1 s of this touch.
    private func mostInOneSecond() -> Int {
        var most = 0, first = 0
        for (i, t) in tapTimes.enumerated() {
            while t - tapTimes[first] >= 1 { first += 1 }
            most = max(most, i - first + 1)
        }
        return most
    }

    /// The whole seconds from the touch's start with more than 30 played taps.
    private func secondsOver30() -> Int {
        var bins: [Int: Int] = [:]
        for t in tapTimes { bins[Int((t - downAt).rounded(.down)), default: 0] += 1 }
        return bins.values.filter { $0 > 30 }.count
    }
}
