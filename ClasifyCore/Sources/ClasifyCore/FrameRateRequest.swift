/// CLA-364 (Jason "Sure" 17:40 JST 12-17, the small try): on the iPhone, the app asks the screen
/// for 120 Hz only while a large move runs, and lets it go when the move ends. A large move is a
/// screen move (push, pop, doors, flip, fly, fly back; `MoveFrames`) or the Cover Flow strip while
/// it steps, glides or coasts (`CoverFlowGlideProbe`). Small effects (the wheel highlight, the title
/// scroll, the loading sweep, toasts) never ask. The app's one display link asks with `minimum`,
/// `maximum` and `preferred` and runs only while `wanted`; the system may still hold 60 (Low Power
/// Mode, heat). This type is the decision only: plain values, testable on Linux.
public struct FrameRateRequest: Sendable, Equatable {
    /// Apple's range for high-impact animations ("Optimizing ProMotion").
    public static let minimum = 80, maximum = 120, preferred = 120
    /// A screen move whose end never comes (its view went away) lets the request go at its own
    /// length plus this, and never later than `capMax` after it began. Screen moves only: the
    /// glide ends when the strip rests (`CoverFlowGlideProbe.gliding`), and a coast can run longer.
    public static let capExtra = 0.3, capMax = 1.5

    /// Did the move ask for 120 Hz, for its play log line.
    public enum Asked: Sendable, Equatable {
        case yes
        /// The request went at the cap, before the move's end came.
        case capHit
        /// `Features.fastFrames` is off.
        case switchOff
        /// The app was not in front, or the screen was dark, at some time in the move.
        case held

        public var text: String {
            switch self {
            case .yes: "asked 120 yes"
            case .capHit: "asked 120 yes, cap hit"
            case .switchOff: "asked 120 no (switch off)"
            case .held: "asked 120 no (app away or dark)"
            }
        }
    }

    /// One screen move's request, for its line: what was asked, and the display link's frame
    /// period seen during it (the median, seconds; nil with no tick).
    public struct MoveReport: Sendable, Equatable {
        public var asked: Asked
        public var period: Double?

        public init(asked: Asked, period: Double?) {
            self.asked = asked
            self.period = period
        }
    }

    private struct Move: Sendable, Equatable {
        var seq: Int
        var until: Double
        var capHit = false
        var held = false
        var periods: [Double] = []
    }

    /// `Features.fastFrames`: off, nothing is ever asked (the moves still get their line).
    public let enabled: Bool
    /// The app is not in front, or the screen is dark: nothing is asked, also for a move or a
    /// glide that begins then (Codex on #977: Now Playing can open by itself behind Control
    /// Center). It lasts until the app is in front and lit again.
    public private(set) var held = false
    private var move: Move?

    public init(enabled: Bool) { self.enabled = enabled }

    /// A screen move with an animation of `length` seconds began at `now`. A move that was still
    /// on has ended before (`moveEnded`), so the new one owns the request.
    public mutating func moveBegan(seq: Int, length: Double, at now: Double) {
        move = Move(seq: seq, until: now + min(length + Self.capExtra, Self.capMax), held: held)
    }

    /// The move `seq` ended: its report. Nil when another move owns the request now (an old
    /// move's late end), or none runs: then nothing changes.
    public mutating func moveEnded(seq: Int) -> MoveReport? {
        guard let move, move.seq == seq else { return nil }
        self.move = nil
        let asked: Asked = !enabled ? .switchOff : move.held ? .held : move.capHit ? .capHit : .yes
        return MoveReport(asked: asked, period: Self.median(move.periods))
    }

    /// A display link tick at `now`, with the link's frame period. It counts for the running move,
    /// and the cap ends a move that never ended. True: the link keeps running.
    public mutating func tick(at now: Double, period: Double, gliding: Bool) -> Bool {
        if enabled, !held, var running = move, !running.capHit {
            if now > running.until {
                running.capHit = true
            } else {
                running.periods.append(period)
            }
            move = running
        }
        return wanted(at: now, gliding: gliding)
    }

    /// Ask for the fast rate now: a screen move runs (under its cap) or the strip glides.
    public func wanted(at now: Double, gliding: Bool) -> Bool {
        guard enabled, !held else { return false }
        if gliding { return true }
        guard let move else { return false }
        return !move.capHit && !move.held && now <= move.until
    }

    /// The app left the front or the screen went dark (Screen On): true. A move that runs then
    /// asks no more. False: the app is in front and lit again.
    public mutating func setHeld(_ held: Bool) {
        self.held = held
        if held { move?.held = true }
    }

    private static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        return sorted.count % 2 == 1 ? sorted[sorted.count / 2] : (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
    }

    /// The glide line's part: what the glide asked.
    public var glideAsked: Asked { enabled ? .yes : .switchOff }
}

/// CLA-364: the iPhone's one `FrameRateRequest`, shared by the skin's move probe (`MoveProbe`
/// begins and ends each screen move) and the app's display link (`PhoneFrameRate` ticks it).
/// The Mac has none.
@MainActor
public final class FrameRateRequests {
    public private(set) var request: FrameRateRequest
    /// Called when a screen move begins with the request on: the app starts its display link.
    public var onMoveStart: (() -> Void)?
    private let now: () -> Double

    public init(enabled: Bool, now: @escaping () -> Double) {
        request = FrameRateRequest(enabled: enabled)
        self.now = now
    }

    public func moveBegan(seq: Int, length: Double) {
        let t = now()
        request.moveBegan(seq: seq, length: length, at: t)
        if request.wanted(at: t, gliding: false) { onMoveStart?() }
    }

    public func moveEnded(seq: Int) -> FrameRateRequest.MoveReport? { request.moveEnded(seq: seq) }

    /// A display link tick. True while a screen move wants the fast rate.
    public func tick(at time: Double, period: Double, gliding: Bool) -> Bool {
        request.tick(at: time, period: period, gliding: gliding)
    }

    public func setHeld(_ held: Bool) { request.setHeld(held) }
}
