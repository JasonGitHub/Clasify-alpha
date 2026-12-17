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
    public static func line(_ phase: String, times: [Double], draws: [Double], interval: Double,
                            screenMax: Int, lowPower: Bool) -> String {
        let steps = zip(times, times.dropFirst()).map { $1 - $0 }
        let length = (times.last ?? 0) - (times.first ?? 0)
        let count = "\(times.count) frame\(times.count == 1 ? "" : "s")"
        return "first run \(phase): \(Int((max(0, length) * 1000).rounded())) ms, \(count), "
            + "step p50 \(ms(percentile(steps, 0.5))) ms, p95 \(ms(percentile(steps, 0.95))) ms, "
            + "dropped \(dropped(times, interval: interval)), "
            + "draw p50 \(ms(percentile(draws, 0.5))) ms, p95 \(ms(percentile(draws, 0.95))) ms, "
            + "screen max \(screenMax), low power \(lowPower ? "yes" : "no")"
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
