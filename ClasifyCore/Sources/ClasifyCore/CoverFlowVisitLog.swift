/// CLA-308 (log only, the phone): why Cover Flow draws covers empty while they are on disk.
/// One visit's counts, from open to close; `ArtworkLoader` fills it and writes `line()` when
/// Cover Flow closes. No names or URLs: only counts, cover IDs stay in memory for "read again".
public struct CoverFlowVisitLog: Sendable {
    /// A drawn cover's state at its first empty draw.
    public enum Miss: Sendable {
        /// Its load runs already.
        case loading
        /// Not in memory and no load ran for it in this visit.
        case notStarted
        /// It was in memory earlier in this visit, and left it.
        case dropped
    }

    private(set) var loading = 0, notStarted = 0, dropped = 0
    /// Seconds from a cover's first empty draw to its arrival, the longest.
    private(set) var longestEmpty = 0.0
    /// Seconds per load from disk: the whole load, and its disk part (the wait for the
    /// store and the read, up to the decode).
    private(set) var diskLoads: [Double] = [], diskParts: [Double] = []
    private var readFromDisk: Set<String> = []
    private(set) var readAgain = 0
    private(set) var mostWaiting = 0
    /// Covers drawn empty that left Cover Flow's load line before their load started, so they
    /// were never loaded (plan 2, step 2).
    private(set) var takenOff = 0
    private var moveTimes: [Double] = []
    private(set) var fastest = 0

    public init() {}

    public mutating func miss(_ kind: Miss) {
        switch kind {
        case .loading: loading += 1
        case .notStarted: notStarted += 1
        case .dropped: dropped += 1
        }
    }

    /// A cover drawn empty arrived `seconds` after its first empty draw.
    public mutating func emptyEnded(after seconds: Double) { longestEmpty = max(longestEmpty, seconds) }

    /// A cover came from disk: the whole load and its disk part, in seconds.
    public mutating func diskLoad(_ coverID: String, total: Double, disk: Double) {
        diskLoads.append(total)
        diskParts.append(disk)
        if !readFromDisk.insert(coverID).inserted { readAgain += 1 }
    }

    /// Loads in flight now (all covers, not only Cover Flow's).
    public mutating func waiting(_ count: Int) { mostWaiting = max(mostWaiting, count) }

    /// `count` covers drawn empty left the load line before their load started.
    public mutating func tookOff(_ count: Int) { takenOff += max(0, count) }

    /// The middle moved at `time` (seconds, any clock that only goes forward).
    public mutating func moved(at time: Double) {
        moveTimes.append(time)
        moveTimes.removeAll { time - $0 >= 1 }
        fastest = max(fastest, moveTimes.count)
    }

    /// "cover flow: empty draws: 12 loading, 20 not started, 6 dropped before, longest empty 340 ms;
    /// loads from disk: 820, median 45 ms, max 900 ms, disk part median 30 ms; read again 610;
    /// most waiting 24; taken off the line 5; fastest 1 s 18 moves"
    public func line() -> String {
        func ms(_ seconds: Double) -> String { "\(Int((seconds * 1000).rounded())) ms" }
        return "cover flow: empty draws: \(loading) loading, \(notStarted) not started, \(dropped) dropped before, "
            + "longest empty \(ms(longestEmpty)); loads from disk: \(diskLoads.count), median \(ms(Self.median(diskLoads))), "
            + "max \(ms(diskLoads.max() ?? 0)), disk part median \(ms(Self.median(diskParts))); read again \(readAgain); "
            + "most waiting \(mostWaiting); taken off the line \(takenOff); fastest 1 s \(fastest) moves"
    }

    static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted(), mid = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
    }
}
