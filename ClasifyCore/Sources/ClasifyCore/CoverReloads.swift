/// CTO 12-18 (log only, plan C): at the iPhone first run's exit the same covers load again and
/// again (build 130: disk loads 11 -> 1430 in 7 s; one playlist cover every ~23 ms). Per second
/// of loads, `ArtworkLoader` counts the loads, the covers loaded more than once, and the loads of
/// a cover that arrived less than 1 s before (it was in memory and is not found now), and how many
/// of those the loader wanted to keep. Counts only: no names, no IDs. No line when nothing repeats.
public struct CoverReloads: Sendable {
    /// The length of one count, in seconds.
    public static let window = 1.0
    private var start: Double?
    private var loads = 0
    private var perCover: [String: Int] = [:]
    private var soonAgain: Set<String> = []
    private var wantedAgain: Set<String> = []

    public init() {}

    /// A load of `coverID` starts. `arrivedAt`: when it last arrived (same clock as `now`). The
    /// line of the second that ended before it, if any.
    public mutating func started(_ coverID: String, now: Double, arrivedAt: Double?, wanted: Bool) -> String? {
        let line = tick(now: now)
        if start == nil { start = now }
        loads += 1
        perCover[coverID, default: 0] += 1
        if let arrivedAt, now - arrivedAt < Self.window {
            soonAgain.insert(coverID)
            if wanted { wantedAgain.insert(coverID) }
        }
        return line
    }

    /// The line once a second of loads is over, then a new count. Nil before, or with no repeat.
    public mutating func tick(now: Double) -> String? {
        guard let start, now - start >= Self.window else { return nil }
        let repeated = perCover.values.filter { $0 > 1 }
        let line = repeated.isEmpty && soonAgain.isEmpty ? nil
            : "cover reloads: \(loads) loads in \(Int(((now - start) * 1000).rounded())) ms, "
                + "\(repeated.count) cover\(repeated.count == 1 ? "" : "s") loaded more than once (most \(repeated.max() ?? 1) times), "
                + "\(soonAgain.count) loaded again within 1 s of arriving, \(wantedAgain.count) of them wanted"
        self = CoverReloads()
        return line
    }
}
