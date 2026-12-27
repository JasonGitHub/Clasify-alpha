#if os(macOS)  // Mac only (the 3D device and its frame test).
/// CLA-405 (log only, for the frame test): what the main thread did while a turn got no frame.
/// The app's `FrameTest` tells it each step of the main run loop, with the time and the main
/// thread's own CPU time. For a gap, `line` gives each part's time and CPU time in ms. A long
/// part with little CPU time waited (for the window server, the GPU or a lock), or the machine
/// did not run it. It keeps times and these fixed names only.
public struct K3DMainPhases {
    public enum Phase: String, CaseIterable, Sendable {
        /// Nothing to do: nobody woke the main thread.
        case asleep
        /// The work that woke it: a timer, the display link, a block on the main queue.
        case woke
        /// Run loop sources and blocks.
        case sources
        /// Layout, drawing and Core Animation's commit, before the run loop sleeps.
        case display
        /// Between two runs of the run loop: AppKit handles an event.
        case event
    }

    private struct Part { let phase: Phase, start: Double, end: Double, cpu: Double }
    private var parts: [Part] = []
    private var now: (phase: Phase, start: Double, cpu: Double)?
    /// The parts kept: some seconds of them, far more than one gap.
    static let kept = 2000

    public init() {}

    /// The main thread goes into `phase` at `time`, in seconds; `cpu`: its CPU time so far.
    public mutating func enter(_ phase: Phase, at time: Double, cpu: Double) {
        guard now?.phase != phase else { return }
        if let now { parts.append(Part(phase: now.phase, start: now.start, end: time, cpu: cpu - now.cpu)) }
        if parts.count >= 2 * Self.kept { parts.removeFirst(parts.count - Self.kept) }
        now = (phase, time, cpu)
    }

    /// The gap's line: each phase as "ms/CPU ms", then the longest single part and when it began,
    /// in ms after `from`. A part only partly in the gap counts its CPU time by the same share.
    public func line(from: Double, to: Double, cpu: Double) -> String {
        var all = parts
        if let now { all.append(Part(phase: now.phase, start: now.start, end: max(to, now.start), cpu: cpu - now.cpu)) }
        var sums: [Phase: (time: Double, cpu: Double)] = [:]
        var longest: (phase: Phase, at: Double, time: Double, cpu: Double)?
        for part in all where part.end > from && part.start < to {
            let start = max(part.start, from), time = min(part.end, to) - start
            let used = part.cpu * time / (part.end - part.start)
            sums[part.phase, default: (0, 0)].time += time
            sums[part.phase, default: (0, 0)].cpu += used
            if time > longest?.time ?? 0 { longest = (part.phase, start - from, time, used) }
        }
        func ms(_ seconds: Double) -> String { String(Int((seconds * 1000).rounded())) }
        let each = Phase.allCases.map { phase in
            let sum = sums[phase] ?? (0, 0)
            return "\(phase.rawValue)=\(ms(sum.time))/\(ms(sum.cpu))"
        }.joined(separator: " ")
        let most = longest.map { "\($0.phase.rawValue) at=\(ms($0.at)) ms=\(ms($0.time)) cpu=\(ms($0.cpu))" } ?? "none"
        return "mainDid gap=\(ms(to - from)) \(each) longest=\(most)"
    }
}
#endif
