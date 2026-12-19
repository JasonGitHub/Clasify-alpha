import Foundation

/// iPhone first run "Fade in" (CTO plan review: frame cost measured, log only): one play log
/// line per part of the first run (the opening, Hello, and in PR C the flow). The times are the
/// frames the skin drew for it (its timeline's frames), and the draw times are how long the
/// skin took to make each frame's drawing commands. The line has no song, album or artist names.
public enum FirstRunFrames {
    /// "first run hello: 3000 ms, 180 frames, step p50 16.7 ms, p95 17.1 ms, dropped 1, draw p50
    /// 2.1 ms, p95 3.4 ms, screen max 120, low power no". `times` are the frame times in seconds,
    /// oldest first; `draws` each frame's draw time in seconds. A step is the time between two
    /// frames. `dropped` counts the frames a clock of `interval` seconds missed.
    ///
    /// First run 120 (CTO, 12-18): with `link` (the phone's display link in the same time) the
    /// line also has the longest step and when it came after the first frame, the dropped frames
    /// counted twice (against 60 Hz as before, for build 128's logs, and against the display
    /// period seen), what was asked, the display period and the link's ticks, and `marks`
    /// (seconds on the frames' clock, e.g. "menu built") as times after the first frame:
    /// "..., longest 27.3 ms at +12 ms, dropped 16 (60 Hz) / 40 (display), draw ..., low power no,
    /// asked 120 yes, display 8.3 ms, link ticks 190, menu built at +4 ms".
    public static func line(_ phase: String, times: [Double], draws: [Double], interval: Double,
                            screenMax: Int, lowPower: Bool,
                            link: FrameRateRequest.MoveReport? = nil, marks: [(String, Double)] = [],
                            notes: [String] = []) -> String {
        let steps = zip(times, times.dropFirst()).map { $1 - $0 }
        let length = (times.last ?? 0) - (times.first ?? 0)
        let count = "\(times.count) frame\(times.count == 1 ? "" : "s")"
        var drops = "dropped \(dropped(times, interval: interval))"
        var longest = ""
        if let link {
            let display = link.period.map { "\(dropped(times, interval: $0))" } ?? "-"
            drops += " (60 Hz) / \(display) (display)"
            let top = Self.longestSteps(times, count: notes.isEmpty ? 1 : 2)
            if let first = times.first, !top.isEmpty {
                // First-run freezes: with `notes` (`FirstRunWork`), each of the two longest steps
                // says the work in it: "longest 98.2 ms at +1427 ms (reads 61.0 ms, other 30.2 ms),
                // second 50.1 ms at +1890 ms (other 50.1 ms), ".
                for (k, i) in top.enumerated() {
                    let note = k < notes.count ? " " + notes[k] : ""
                    longest += (k == 0 ? "longest " : "second ")
                        + "\(ms(steps[i])) ms at +\(Int(((times[i + 1] - first) * 1000).rounded())) ms\(note), "
                }
            } else {
                longest = "longest - ms, "
            }
        }
        var end = "screen max \(screenMax), low power \(lowPower ? "yes" : "no")"
        if let link {
            end += ", \(link.asked.text), display \(ms(link.period)) ms, link ticks \(link.ticks.map { "\($0)" } ?? "-")"
            for (name, at) in marks {
                let after = times.first.map { Int(((at - $0) * 1000).rounded()) }
                end += ", \(name) at " + (after.map { ($0 < 0 ? "" : "+") + "\($0) ms" } ?? "-")
            }
        }
        return "first run \(phase): \(Int((max(0, length) * 1000).rounded())) ms, \(count), "
            + "step p50 \(ms(percentile(steps, 0.5))) ms, p95 \(ms(percentile(steps, 0.95))) ms, "
            + longest + drops + ", "
            + "draw p50 \(ms(percentile(draws, 0.5))) ms, p95 \(ms(percentile(draws, 0.95))) ms, "
            + end
    }

    /// The places of the `count` longest steps (step `i` runs from `times[i]` to `times[i + 1]`),
    /// longest first; the first of equal steps first.
    public static func longestSteps(_ times: [Double], count: Int) -> [Int] {
        let steps = zip(times, times.dropFirst()).map { $1 - $0 }
        return Array(steps.indices.sorted { steps[$0] != steps[$1] ? steps[$0] > steps[$1] : $0 < $1 }.prefix(count))
    }

    /// The frames a clock of `interval` seconds missed: a step of 2.4 intervals missed 1, a step
    /// of 3 missed 2.
    public static func dropped(_ times: [Double], interval: Double) -> Int {
        guard interval > 0 else { return 0 }
        return zip(times, times.dropFirst()).reduce(0) { $0 + max(0, Int((($1.1 - $1.0) / interval).rounded()) - 1) }
    }

    /// The nearest-rank percentile `p` (0 to 1) of `values`. Nil with no values.
    public static func percentile(_ values: [Double], _ p: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let rank = Int((p * Double(sorted.count)).rounded(.up))
        return sorted[min(max(rank, 1), sorted.count) - 1]
    }

    private static func ms(_ seconds: Double?) -> String {
        seconds.map { String(format: "%.1f", $0 * 1000) } ?? "-"
    }
}
