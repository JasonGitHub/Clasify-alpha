/// #1248 (log only; Jason: the album strip's drag "isn't smooth as the main"): one play log line
/// per drag on the album screen, written at the lift, numbers only:
/// "inner drag: moves 42 in 512 ms (82 a second), longest gap 9 ms, gaps over 25 ms 0, fast rate asked yes, lift 640 pt/s".
/// - moves: the finger's move events the screen got; at 120 Hz with a free main thread, about
///   120 a second. A busy main thread joins them, so fewer come, with longer gaps.
/// - longest gap and gaps over 25 ms: between two moves (the first from the finger down).
/// - fast rate asked: the screen asked for the fast frame rate at the lift (`InnerFrameRate`).
/// - lift: the finger's speed at the lift, in design points a second.
public struct InnerDragLog: Equatable, Sendable {
    private let start: Double
    private var last: Double
    private var moves = 0, over25 = 0
    private var longest = 0.0

    /// The finger came down at `time` (seconds, any clock).
    public init(at time: Double) {
        start = time
        last = time
    }

    /// A move event at `time`.
    public mutating func moved(at time: Double) {
        let gap = max(0, time - last)
        moves += 1
        longest = max(longest, gap)
        if gap > 0.025 { over25 += 1 }
        last = time
    }

    /// The line at the lift at `time`.
    public func line(at time: Double, liftSpeed: Double, fastAsked: Bool) -> String {
        let span = max(0, time - start)
        let ms = Int((span * 1000).rounded()), perSecond = span > 0 ? Int((Double(moves) / span).rounded()) : 0
        return "inner drag: moves \(moves) in \(ms) ms (\(perSecond) a second), longest gap \(Int((longest * 1000).rounded())) ms, "
            + "gaps over 25 ms \(over25), fast rate asked \(fastAsked ? "yes" : "no"), lift \(Int(abs(liftSpeed).rounded())) pt/s"
    }
}
