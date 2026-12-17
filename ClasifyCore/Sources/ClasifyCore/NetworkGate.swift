/// CLA-367 (Jason: "I see loading even when there's no network"): the phone asks Apple's
/// catalog for no cover while the network path (`NWPathMonitor`) is unsatisfied. Each catalog
/// read waits up to ~4 s for its tries offline, and the rows wait for it. A skipped ask is
/// noted, and when the path comes back the lists read again, so the missing covers fill.
/// Before the first path (and on the Mac, which never reads one) the network counts as there.
public struct NetworkGate: Sendable {
    /// The last path: true satisfied, false unsatisfied, nil none yet.
    public private(set) var satisfied: Bool?
    /// A catalog ask was skipped since the network went.
    public private(set) var skipped = false

    public init() {}

    /// A catalog ask is about to start: false skips it (no network) and notes the skip.
    public mutating func mayAsk() -> Bool {
        guard satisfied == false else { return true }
        skipped = true
        return false
    }

    /// A new path. True once when the network came back after a skipped ask: read again now.
    public mutating func path(satisfied ok: Bool) -> Bool {
        let back = satisfied == false && ok
        satisfied = ok
        guard back, skipped else { return false }
        skipped = false
        return true
    }
}
