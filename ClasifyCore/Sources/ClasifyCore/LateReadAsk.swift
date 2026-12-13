/// CLA-254: when reads that the playlist list stopped waiting for end later with a result, the
/// app asks for one reread, so the result shows with no action by the user. At most one ask
/// until `forget()` (a log out), so slow reads never loop: a reread whose reads are slow again
/// does not ask again. A read that ends with no result asks nothing.
public struct LateReadAsk: Sendable {
    /// The reads still running when the list stopped waiting.
    public private(set) var late: Set<String> = []
    private var found = false
    public private(set) var asked = false

    public init() {}

    /// The list stopped waiting; these reads still run.
    public mutating func waitEnded(stillReading: some Sequence<String>) {
        late.formUnion(stillReading)
    }

    /// A read ended, with or without a result. True when the app asks for the reread now: the
    /// last late read ended, one of them had a result, and no reread was asked before.
    public mutating func readEnded(_ id: String, found result: Bool) -> Bool {
        guard late.remove(id) != nil else { return false }  // the list had waited for it
        if result { found = true }
        guard late.isEmpty, found, !asked else { return false }
        asked = true
        found = false
        return true
    }

    public mutating func forget() { self = LateReadAsk() }
}
