/// CLA-364 (Jason "Sure" 17:40 JST 12-17, the small try): on the iPhone, the app asks the screen
/// for 120 Hz only while a large move runs, and lets it go when the move ends. A large move is a
/// screen move (push, pop, doors, flip, fly, fly back; `MoveFrames`) or the Cover Flow strip while
/// it steps, glides or coasts (`CoverFlowGlideProbe`). Small effects (the wheel highlight, the title
/// scroll, the loading sweep, toasts) never ask. The app's one display link asks with `minimum`,
/// `maximum` and `preferred` and runs only while `wanted`; the system may still hold 60 (Low Power
/// Mode, heat). This type is the decision only: plain values, testable on Linux.
/// First run 120 (Jason "2 yes figure it out", 12-18): the iPhone first run also asks, until a
/// time its state gives (`fast(until:at:)`, `AppState.firstRunFastUntil`).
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
        /// First run: the request covered only part of the phase.
        case part
        /// First run (move-120): the app was away or dark for part of the phase only.
        case heldPart
        /// First run: no request covered the phase.
        case notAsked

        public var text: String {
            switch self {
            case .yes: "asked 120 yes"
            case .capHit: "asked 120 yes, cap hit"
            case .switchOff: "asked 120 no (switch off)"
            case .held: "asked 120 no (app away or dark)"
            case .part: "asked 120 part"
            case .heldPart: "asked 120 yes, app away or dark for part"
            case .notAsked: "asked 120 no"
            }
        }
    }

    /// One screen move's request, for its line: what was asked, and the display link's frame
    /// period seen during it (the median, seconds; nil with no tick).
    /// First run 120 (CTO, 12-18): `ticks` = the display link's callbacks in the same time.
    /// Next to the frames SwiftUI made, it tells a slow main thread (the link misses ticks too)
    /// from SwiftUI pacing (the link ticks about twice per frame). Nil: not counted.
    public struct MoveReport: Sendable, Equatable {
        public var asked: Asked
        public var period: Double?
        public var ticks: Int?
        /// Move-120: the link ticks at which the moving screen's drawn place had changed; nil
        /// when not measured.
        public var drawn: Int?
        /// Move-120 plan 3b: the times of those ticks (the display link's clock), so the line's
        /// frames and fps count what was drawn. Nil when not measured.
        public var drawnTimes: [Double]?
        /// Move-120 plan 3: the move took its place from the app's own clock (`MoveDriver`).
        public var clocked = false

        public init(asked: Asked, period: Double?, ticks: Int? = nil, drawn: Int? = nil,
                    drawnTimes: [Double]? = nil, clocked: Bool = false) {
            self.asked = asked
            self.period = period
            self.ticks = ticks
            self.drawn = drawn
            self.drawnTimes = drawnTimes
            self.clocked = clocked
        }
    }

    /// First run 120: one span of time, seconds on the display link's clock.
    struct Span: Sendable, Equatable {
        var from: Double, to: Double
    }

    /// First run 120: one display link tick, for the phase lines.
    struct Tick: Sendable, Equatable {
        var at: Double, period: Double
    }

    /// The ticks kept for the phase lines: more than the first run's longest time at 120.
    public static let tickKeep = 8000
    /// The request spans and the held spans kept.
    static let spanKeep = 64

    private struct Move: Sendable, Equatable {
        var seq: Int
        var until: Double
        var capHit = false
        var held = false
        var periods: [Double] = []
        var drawn: [Double] = []
        var clocked = false
    }

    /// `Features.fastFrames`: off, nothing is ever asked (the moves still get their line).
    public let enabled: Bool
    /// The app is not in front, or the screen is dark: nothing is asked, also for a move or a
    /// glide that begins then (Codex on #977: Now Playing can open by itself behind Control
    /// Center). It lasts until the app is in front and lit again.
    public private(set) var held = false
    private var move: Move?
    /// First run 120 (Jason "2 yes figure it out", 12-18): the first run asks until this time
    /// (`AppState.firstRunFastUntil`). Always a time, never open: it cannot stick.
    public private(set) var fastUntil: Double?
    /// #1241: the album screen (the Duo's inner display, a phone on its side) asks until this time
    /// while its strip or album moves (`InnerFrameRate.until`). Always a time, never open.
    public private(set) var innerUntil: Double?
    private var fastSpans: [Span] = []
    private var heldSpans: [Span] = []
    private var heldSince: Double?
    private var ticks: [Tick] = []

    public init(enabled: Bool) { self.enabled = enabled }

    /// A screen move with an animation of `length` seconds began at `now`. A move that was still
    /// on has ended before (`moveEnded`), so the new one owns the request.
    /// Move-120 plan 3: `clocked` = the move takes its place from the app's own clock.
    public mutating func moveBegan(seq: Int, length: Double, at now: Double, clocked: Bool = false) {
        move = Move(seq: seq, until: now + min(length + Self.capExtra, Self.capMax), held: held, clocked: clocked)
    }

    /// The move `seq` ended: its report. Nil when another move owns the request now (an old
    /// move's late end), or none runs: then nothing changes.
    public mutating func moveEnded(seq: Int) -> MoveReport? {
        guard let move, move.seq == seq else { return nil }
        self.move = nil
        let asked: Asked = !enabled ? .switchOff : move.held ? .held : move.capHit ? .capHit : .yes
        return MoveReport(asked: asked, period: Self.median(move.periods), ticks: move.periods.count,
                          drawn: move.drawn.count, drawnTimes: move.drawn, clocked: move.clocked)
    }

    /// A display link tick at `now`, with the link's frame period. It counts for the running move,
    /// and the cap ends a move that never ended. True: the link keeps running.
    public mutating func tick(at now: Double, period: Double, gliding: Bool) -> Bool {
        if fastOn(at: now) {  // first run 120: kept for its phase lines only
            ticks.append(Tick(at: now, period: period))
            if ticks.count > Self.tickKeep { ticks.removeFirst(ticks.count - Self.tickKeep / 2) }
        }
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

    /// Move-120: true while the running move asks (under its cap, app in front and lit).
    public func moveAsks(at now: Double) -> Bool {
        guard enabled, !held, let move, !move.capHit, !move.held, now <= move.until else { return false }
        return true
    }

    /// Move-120: at the link tick at `time` during the running move, the moving screen's drawn
    /// place changed.
    public mutating func drawnStep(at time: Double) {
        guard var running = move, !running.capHit, !running.held else { return }
        running.drawn.append(time)
        move = running
    }

    /// Ask for the fast rate now: a screen move runs (under its cap) or the strip glides.
    public func wanted(at now: Double, gliding: Bool) -> Bool {
        guard enabled, !held else { return false }
        if gliding { return true }
        if let fastUntil, now < fastUntil { return true }
        if innerOn(at: now) { return true }  // #1241
        guard let move else { return false }
        return !move.capHit && !move.held && now <= move.until
    }

    /// The app left the front or the screen went dark (Screen On): true. A move that runs then
    /// asks no more. False: the app is in front and lit again.
    public mutating func setHeld(_ held: Bool) {
        self.held = held
        if held { move?.held = true }
    }

    /// `setHeld` at `now`, so the first run's lines can tell a phase that was held.
    public mutating func setHeld(_ held: Bool, at now: Double) {
        if held, !self.held { heldSince = now }
        if !held, let since = heldSince {
            heldSpans.append(Span(from: since, to: now))
            if heldSpans.count > Self.spanKeep { heldSpans.removeFirst() }
            heldSince = nil
        }
        setHeld(held)
    }

    /// First run 120: ask until `until` (nil, or a time already gone: ask no more). A later
    /// time while it asks makes the same span longer; an earlier one ends it there.
    public mutating func fast(until: Double?, at now: Double) {
        let asking = fastUntil.map { now < $0 } ?? false
        guard let until, until > now else {
            if asking, !fastSpans.isEmpty { fastSpans[fastSpans.count - 1].to = now }
            fastUntil = nil
            return
        }
        if asking, !fastSpans.isEmpty {
            fastSpans[fastSpans.count - 1].to = until
        } else {
            fastSpans.append(Span(from: now, to: until))
            if fastSpans.count > Self.spanKeep { fastSpans.removeFirst() }
        }
        fastUntil = until
    }

    /// First run 120: the first run's request asks now.
    public func fastOn(at now: Double) -> Bool { fastUntil.map { now < $0 } ?? false }

    /// #1241: the album screen asks until `until` (nil, or a time already gone: it asks no more).
    /// Each call replaces the last: an earlier time ends the request there.
    public mutating func inner(until: Double?, at now: Double) {
        innerUntil = until.flatMap { $0 > now ? $0 : nil }
    }

    /// #1241: the album screen's request asks now.
    public func innerOn(at now: Double) -> Bool { innerUntil.map { now < $0 } ?? false }

    /// First run 120: one phase of the first run, from its first frame to its last: what was
    /// asked, the median link period and the link's ticks in that time.
    public func phase(from: Double, to: Double) -> MoveReport {
        let inside = ticks.filter { $0.at >= from && $0.at <= to }
        let asked: Asked
        var spans = heldSpans
        if let heldSince { spans.append(Span(from: heldSince, to: .infinity)) }
        let wasHeld = spans.contains { $0.from <= to && $0.to >= from }
        let heldAll = spans.contains { $0.from <= from && $0.to >= to }
        if !enabled {
            asked = .switchOff
        } else if heldAll {
            asked = .held
        } else if wasHeld {
            asked = .heldPart
        } else if fastSpans.contains(where: { $0.from <= from + 0.001 && $0.to >= to - 0.001 }) {
            asked = .yes
        } else if fastSpans.contains(where: { $0.from <= to && $0.to >= from }) {
            asked = .part
        } else {
            asked = .notAsked
        }
        return MoveReport(asked: asked, period: Self.median(inside.map(\.period)), ticks: inside.count)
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

    public func moveBegan(seq: Int, length: Double, clocked: Bool = false) {
        let t = now()
        request.moveBegan(seq: seq, length: length, at: t, clocked: clocked)
        if request.wanted(at: t, gliding: false) { onMoveStart?() }
    }

    public func moveEnded(seq: Int) -> FrameRateRequest.MoveReport? { request.moveEnded(seq: seq) }

    /// A display link tick. True while a screen move wants the fast rate.
    public func tick(at time: Double, period: Double, gliding: Bool) -> Bool {
        request.tick(at: time, period: period, gliding: gliding)
    }

    public func setHeld(_ held: Bool) { request.setHeld(held, at: now()) }

    /// First run 120: ask until `until` (the link's clock; nil: ask no more). True when the
    /// request asks now and the link must run: the app starts it.
    @discardableResult
    public func fast(until: Double?) -> Bool {
        let t = now()
        request.fast(until: until, at: t)
        return request.wanted(at: t, gliding: false)
    }

    /// #1241: the album screen asks until `until` (the link's clock; nil: ask no more). When the
    /// request asks now, the app starts its display link (`onMoveStart`); the link stops by itself
    /// at its first tick after `until`.
    public func inner(until: Double?) {
        let t = now()
        request.inner(until: until, at: t)
        if request.innerOn(at: t) && request.wanted(at: t, gliding: false) { onMoveStart?() }
    }

    /// First run 120: one phase's report (`FrameRateRequest.phase`).
    public func phase(from: Double, to: Double) -> FrameRateRequest.MoveReport { request.phase(from: from, to: to) }

    /// Move-120: true while the running move asks.
    public var moveAsks: Bool { request.moveAsks(at: now()) }

    /// Move-120: the moving screen's drawn place changed at this link tick (`time`, the link's clock).
    public func drawnStep(at time: Double) { request.drawnStep(at: time) }
}
