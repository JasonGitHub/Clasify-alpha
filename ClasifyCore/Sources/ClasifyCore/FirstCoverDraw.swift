import Foundation

/// CLA-416 (log only): how long after the app start the main menu draws its first cover, and
/// where that cover came from. One line per launch, for example "main half: first cover drawn
/// 84 ms after start, from disk at start (12 ms)". Numbers and fixed words only. In memory only.
public struct FirstCoverDraw: Sendable, Equatable {
    /// The main menu's covers and the start, until the line is written.
    private var covers: Set<String> = []
    private var start = 0.0
    private var sources: [String: String] = [:]

    public init() {}

    /// The app started, with `covers` as the main menu's covers.
    public mutating func started(_ covers: Set<String>, at now: Double) {
        self.covers = covers
        start = now
        sources = [:]
    }

    /// A cover landed in memory. `source`: `HalfCoverWatch.source`'s words.
    public mutating func arrived(_ id: String, source: String) {
        if covers.contains(id) { sources[id] = source }
    }

    /// The first cover was read and decoded before the first frame, in `seconds`.
    public mutating func readAtStart(_ id: String, seconds: Double) {
        arrived(id, source: "disk at start (\(HalfCoverWatch.ms(seconds)) ms)")
    }

    /// The panel drew cover `id`. The line, once.
    public mutating func shown(_ id: String, at now: Double) -> String? {
        guard covers.contains(id) else { return nil }
        covers = []
        return "main half: first cover drawn \(HalfCoverWatch.ms(now - start)) ms after start, from \(sources[id] ?? "memory")"
    }
}
