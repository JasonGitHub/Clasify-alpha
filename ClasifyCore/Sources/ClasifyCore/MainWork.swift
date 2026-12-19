import Foundation

/// First-run freezes (log only; Jason's OK 16:17 JST 12-19): while the first run moves, the
/// iPhone times its named main-actor work. The first-run frame lines then say, for their two
/// longest steps, which work was the longest inside each step, and how much of the step was
/// "other" (SwiftUI's own layout and drawing, which no span times).
/// Smooth moves PR 1 (log only; Jason's OK 18:19 JST 12-19): it is also on while a screen move,
/// a move clock hold or a Cover Flow glide runs, and for `linger` after (`active`), so the move
/// lines and the Cover Flow gaps line name the work in their slowest steps. The phone then also
/// times the run loop: "draw" (SwiftUI's update, layout and commit, before the run loop waits)
/// and "main tasks" (a run loop pass less the named work in it: task jobs such as the read code
/// between its awaits). Off, the phone's run loop observers are gone (`onChange`).
///
/// A span times one synchronous part of the work: `measure` takes a closure that cannot wait,
/// so a span never holds the time of an `await`. Spans can nest (a store send inside the beat):
/// each span's own time is its time less the spans it held, so nothing counts twice.
/// The kinds are fixed words ("beat:rememberCovers", "reads:merge", "draw") or "send" with an
/// `Action` case name; no names, IDs or payloads. Off (the Mac, and the phone outside these
/// times), `measure` only runs the work.
@MainActor public final class MainWork {
    public static let shared = MainWork()
    /// At most this many spans at once (about 10 s of flow has a few hundred; a move or a glide
    /// with the run loop spans about 300 a second). At the cap the spans older than `window` go.
    public static let cap = 5_000
    /// Smooth moves: a step's note is written at most this long after the step (a move ends in
    /// 0.5 s; a Cover Flow gap is noted at the frame that ends it).
    public static let window = 2.0
    /// Smooth moves: on for this long after the last move, hold or glide ended.
    public static let linger = 1.0

    public struct Span: Equatable, Sendable {
        public var kind: String
        public var start: Double, end: Double
        /// The span that held it, by its place in `spans` (nil: none).
        public var parent: Int?
    }

    public private(set) var spans: [Span] = []
    public private(set) var on = false
    private var open: [Int] = []
    /// The first run moves (`set(on:)`).
    private var firstRun = false
    /// Smooth moves: a move, hold or glide runs; or on until this time after one (`active`).
    private var moving = false
    private var lingerUntil = -Double.infinity
    /// Smooth moves: called when `on` changes (the phone adds or removes its run loop observers).
    public var onChange: (@MainActor (Bool) -> Void)?
    /// The phone sets its frames' clock (`CACurrentMediaTime`), so spans and frames match.
    public var clock: @MainActor () -> Double = { ProcessInfo.processInfo.systemUptime }

    public init() {}

    /// The first run moves (on) or not. On: a new run, the old spans go. Off: the spans stay for
    /// the lines still to come.
    public func set(on: Bool) {
        firstRun = on
        update(now: clock())
    }

    /// Smooth moves: whether a screen move, a move clock hold or a Cover Flow glide runs at `now`.
    /// On at once; off `linger` after the last one ended (a later call with `running` false turns
    /// it off: the phone's beat and display link call it).
    public func active(_ running: Bool, now: Double) {
        if moving && !running { lingerUntil = now + Self.linger }
        moving = running
        update(now: now)
    }

    private func update(now: Double) {
        let wanted = firstRun || moving || now < lingerUntil
        guard wanted != on else { return }
        if wanted && open.isEmpty { spans = [] }
        on = wanted
        onChange?(wanted)
    }

    /// Times `work`, one synchronous part of the main actor's work.
    @discardableResult
    public func measure<T>(_ kind: @autoclosure () -> String, _ work: () throws -> T) rethrows -> T {
        guard let i = begin(kind()) else { return try work() }
        defer { end(i) }
        return try work()
    }

    /// Smooth moves: opens a span that `end` closes, for work that is not one closure (the phone's
    /// run loop observers). Nil when off or full.
    public func begin(_ kind: @autoclosure () -> String) -> Int? {
        guard on else { return nil }
        if spans.count >= Self.cap && open.isEmpty { trim(before: clock() - Self.window) }
        guard spans.count < Self.cap else { return nil }
        let i = spans.count
        spans.append(Span(kind: kind(), start: clock(), end: .nan, parent: open.last))
        open.append(i)
        return i
    }

    /// Closes span `i` and any span still open inside it. Nothing for a span not open.
    public func end(_ i: Int?) {
        guard let i, let at = open.lastIndex(of: i) else { return }
        let now = clock()
        for j in open[at...] where j < spans.count { spans[j].end = now }
        open.removeSubrange(at...)
    }

    /// Smooth moves (for Builder 2's list builds, nonisolated code on the main thread): a span
    /// that just ended, timed by its caller from `start` (read from `clock()`) to now. It nests in
    /// the open span, as `measure`. Spans opened inside it are not its children.
    public func record(_ kind: String, from start: Double) {
        guard on else { return }
        if spans.count >= Self.cap && open.isEmpty { trim(before: clock() - Self.window) }
        guard spans.count < Self.cap else { return }
        spans.append(Span(kind: kind, start: start, end: clock(), parent: open.last))
    }

    /// Smooth moves: the spans that ended before `time` go. A span's parent ends after it, so
    /// every kept span keeps its parent. Only with no span open: an open span's place (`begin`'s
    /// answer) must not move.
    private func trim(before time: Double) {
        var place: [Int: Int] = [:]
        var kept: [Span] = []
        for (i, s) in spans.enumerated() where s.end.isNaN || s.end >= time {
            place[i] = kept.count
            var s = s
            s.parent = s.parent.flatMap { place[$0] }
            kept.append(s)
        }
        guard kept.count < spans.count else { return }
        spans = kept
    }

    /// "send " and the case name of `action`, never its values.
    public nonisolated static func send(_ action: Action) -> String { "send " + caseName(action) }

    /// An enum value's case name with no payload: "tracksLoaded", "tick".
    public nonisolated static func caseName(_ value: Any) -> String {
        if let label = Mirror(reflecting: value).children.first?.label { return label }
        return String(String(describing: value).prefix { $0 != "(" && $0 != "." })
    }

    /// The work inside the step from `a` to `b`: the `top` spans with the most own time in it,
    /// and "other", the step less the named time. "(reads 61.0 ms, other 30.2 ms)"; with no span
    /// in it "(other 98.2 ms)". Smooth moves: a "main tasks" span (a run loop pass) counts as
    /// named for its own time only, so "other" is then the time the main thread slept or no
    /// span saw.
    public func note(from a: Double, to b: Double, top: Int = 1) -> String {
        var own: [Int: Double] = [:]
        var named = 0.0
        // Codex on #1083: a span still open (a run loop pass or a draw when a gap is noted at
        // its frame) counts up to now, so the finished spans in it are not called "other".
        let now = clock()
        for (i, s) in spans.enumerated() {
            let end = s.end.isNaN ? now : s.end
            let o = max(0, min(end, b) - max(s.start, a))
            guard o > 0 else { continue }
            own[i, default: 0] += o
            if let p = s.parent { own[p, default: 0] -= o } else { named += o }
        }
        let other = "other \(Self.ms(max(0, b - a - named))) ms"
        let best = own.filter { $0.value > 0.00005 }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(top)
        let parts = best.map { "\(spans[$0.key].kind) \(Self.ms($0.value)) ms" } + [other]
        return "(" + parts.joined(separator: ", ") + ")"
    }

    nonisolated static func ms(_ seconds: Double) -> String { String(format: "%.1f", seconds * 1000) }
}
