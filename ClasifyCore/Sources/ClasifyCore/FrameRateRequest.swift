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
    /// glide ends by its frames (`CoverFlowGlide.pause`), and a coast can run longer.
    public static let capExtra = 0.3, capMax = 1.5

    /// Did the move ask for 120 Hz, for its play log line.
    public enum Asked: Sendable, Equatable {
        case yes
        /// The request went at the cap, before the move's end came.
        case capHit
        /// `Features.fastFrames` is off.
        case switchOff

        public var text: String {
            switch self {
            case .yes: "asked 120 yes"
            case .capHit: "asked 120 yes, cap hit"
            case .switchOff: "asked 120 no (switch off)"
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
        var periods: [Double] = []
    }

    /// `Features.fastFrames`: off, nothing is ever asked (the moves still get their line).
    public let enabled: Bool
    private var move: Move?

    public init(enabled: Bool) { self.enabled = enabled }

    /// A screen move with an animation of `length` seconds began at `now`. A move that was still
    /// on has ended before (`moveEnded`), so the new one owns the request.
    public mutating func moveBegan(seq: Int, length: Double, at now: Double) {
        _ = (seq, length, now)  // CLA-364: not built yet
    }

    /// The move `seq` ended: its report. Nil when another move owns the request now (an old
    /// move's late end), or none runs: then nothing changes.
    public mutating func moveEnded(seq: Int) -> MoveReport? { nil }

    /// A display link tick at `now`, with the link's frame period. It counts for the running move,
    /// and the cap ends a move that never ended. True: the link keeps running.
    public mutating func tick(at now: Double, period: Double, gliding: Bool) -> Bool { false }

    /// Ask for the fast rate now: a screen move runs (under its cap) or the strip glides.
    public func wanted(at now: Double, gliding: Bool) -> Bool { false }

    /// The app left the front, or the screen went dark (Screen On): nothing runs, nothing is asked.
    public mutating func clear() {}

    /// The glide line's part: what the glide asked.
    public var glideAsked: Asked { .yes }
}
