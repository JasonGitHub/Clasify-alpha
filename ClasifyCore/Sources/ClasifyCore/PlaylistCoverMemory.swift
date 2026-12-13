/// CLA-246: the last known covers of the library playlists, by playlist ID, so a playlist list
/// reread never loses a cover it had. The catalog cover read sometimes ends after its time limit
/// (build 33: 2018 ms for a 2 s limit), and then gave no covers at all. Memory only: the caller
/// keeps it, and clears it at log out.
public struct PlaylistCoverMemory<Cover: Sendable>: Sendable {
    public private(set) var known: [String: Cover] = [:]
    /// Goes up at each `forget`. A read takes it when it starts, so an answer from before a log
    /// out never comes back into the memory (`keep(_:from:)`).
    public private(set) var generation = 0

    public init() {}

    /// An answer that came: its covers replace the known ones for the same playlists. A playlist
    /// it has no cover for keeps its known cover. Returns how many covers the answer had.
    @discardableResult
    public mutating func keep(_ answer: [String: Cover]) -> Int {
        known.merge(answer) { _, new in new }
        return answer.count
    }

    /// `keep`, for a read that started at `generation`. An answer from before a `forget` is
    /// dropped: nil.
    @discardableResult
    public mutating func keep(_ answer: [String: Cover], from generation: Int) -> Int? {
        guard generation == self.generation else { return nil }
        return keep(answer)
    }

    /// The covers for the playlists in `ids`: the answer's when it came in time, the known ones
    /// for the others. With no answer (the time limit), the known ones only.
    public func covers(for ids: [String], answer: [String: Cover]?) -> [String: Cover] {
        var covers: [String: Cover] = [:]
        for id in ids {
            if let cover = answer?[id] ?? known[id] { covers[id] = cover }
        }
        return covers
    }

    public mutating func forget() {
        known = [:]
        generation += 1
    }
}
