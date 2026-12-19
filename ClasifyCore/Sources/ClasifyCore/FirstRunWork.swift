import Foundation

/// First-run freezes (log only; Jason's OK 16:17 JST 12-19): while the first run moves, the
/// iPhone times its named main-actor work. The first-run frame lines then say, for their two
/// longest steps, which work was the longest inside each step, and how much of the step was
/// "other" (SwiftUI's own layout and drawing, which no span times).
///
/// A span times one synchronous part of the work: `measure` takes a closure that cannot wait,
/// so a span never holds the time of an `await`. Spans can nest (a store send inside the beat):
/// each span's own time is its time less the spans it held, so nothing counts twice.
/// The kinds are fixed words ("beat", "reads", "covers") or "send" with an `Action` case name;
/// no names, IDs or payloads. Off (the Mac, and the phone outside the first run), `measure`
/// only runs the work.
@MainActor public final class FirstRunWork {
    public static let shared = FirstRunWork()
    /// At most this many spans in one run (about 10 s of flow has a few hundred).
    public static let cap = 5_000

    public struct Span: Equatable, Sendable {
        public var kind: String
        public var start: Double, end: Double
        /// The span that held it, by its place in `spans` (nil: none).
        public var parent: Int?
    }

    public private(set) var spans: [Span] = []
    public private(set) var on = false
    private var open: [Int] = []
    /// The phone sets its frames' clock (`CACurrentMediaTime`), so spans and frames match.
    public var clock: @MainActor () -> Double = { ProcessInfo.processInfo.systemUptime }

    public init() {}

    /// On: a new run, the old spans go. Off: the spans stay for the lines still to come.
    public func set(on: Bool) {
        if on && !self.on && open.isEmpty { spans = [] }
        self.on = on
    }

    /// Times `work`, one synchronous part of the main actor's work.
    @discardableResult
    public func measure<T>(_ kind: @autoclosure () -> String, _ work: () throws -> T) rethrows -> T {
        guard on, spans.count < Self.cap else { return try work() }
        let i = spans.count
        spans.append(Span(kind: kind(), start: clock(), end: .nan, parent: open.last))
        open.append(i)
        defer {
            if !open.isEmpty { open.removeLast() }
            if i < spans.count { spans[i].end = clock() }
        }
        return try work()
    }

    /// "send " and the case name of `action`, never its values.
    public nonisolated static func send(_ action: Action) -> String { "send " + caseName(action) }

    /// An enum value's case name with no payload: "tracksLoaded", "tick".
    public nonisolated static func caseName(_ value: Any) -> String {
        if let label = Mirror(reflecting: value).children.first?.label { return label }
        return String(String(describing: value).prefix { $0 != "(" && $0 != "." })
    }

    /// The work inside the step from `a` to `b`: the span with the most own time in it, and
    /// "other", the step less the named time. "(reads 61.0 ms, other 30.2 ms)"; with no span in
    /// it "(other 98.2 ms)".
    public func note(from a: Double, to b: Double) -> String {
        var own: [Int: Double] = [:]
        var named = 0.0
        for (i, s) in spans.enumerated() where !s.end.isNaN {
            let o = max(0, min(s.end, b) - max(s.start, a))
            guard o > 0 else { continue }
            own[i, default: 0] += o
            if let p = s.parent { own[p, default: 0] -= o } else { named += o }
        }
        let other = "other \(Self.ms(max(0, b - a - named))) ms"
        let top = own.filter { $0.value > 0 }.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }
        guard let top else { return "(\(other))" }
        return "(\(spans[top.key].kind) \(Self.ms(top.value)) ms, \(other))"
    }

    nonisolated static func ms(_ seconds: Double) -> String { String(format: "%.1f", seconds * 1000) }
}
