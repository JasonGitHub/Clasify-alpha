import Foundation

/// Library reads off the main thread (way A, PR 2; plan builder2/reads-off-main/plan.md): a read's
/// build (merge, counts, order) runs on a background task, and only its finished result comes
/// back to the main actor. Two guards:
/// - Session: `reset()` (a log out) makes a build that ends after it give nil: its data is
///   from before and is dropped.
/// - Sequence: builds of one list can end out of order. A build that ends after a newer build of
///   the same list gives the newer result, not its own older one. Its caller still gets an
///   answer, so a read's completion is never dropped (Codex on the plan: a quiet read must still
///   clear its `artReads` token).
@MainActor
public final class OffMainBuilds<Value: Sendable> {
    private var session = 0
    private var started: [String: Int] = [:]
    private var landed: [String: (seq: Int, value: Value)] = [:]

    public init() {}

    /// A log out: builds that run now give nil, and no kept result is given again.
    public func reset() {
        session += 1
        landed = [:]
    }

    /// How many builds of `id` started (tests).
    func startedCount(_ id: String) -> Int { started[id] ?? 0 }

    /// Runs `work` off the main thread. nil when a `reset()` came while it ran.
    public func run(_ id: String, _ work: @escaping @Sendable () async -> Value) async -> Value? {
        let mine = session
        let seq = startedCount(id) + 1
        started[id] = seq
        let value = await Task.detached(priority: .userInitiated, operation: work).value
        guard session == mine else { return nil }
        if let newer = landed[id], newer.seq > seq { return newer.value }
        landed[id] = (seq, value)
        return value
    }
}

extension MergedSongs {
    /// The All list's build (CLA-223): the result and its log lines.
    public struct AllSongs: Sendable {
        /// The songs in `Track.titleOrder`.
        public var tracks: [Track]
        /// Songs by ID in the merge.
        public var seen: Int
        /// The CLA-333 and CLA-340 count lines (counts only).
        public var lines: [String]
        /// Read steps (log only), timed off the main thread.
        public var steps: ReadSteps
    }

    /// The Songs setting All: the Songs list's songs, then each read playlist's songs that came
    /// before in no list, by ID, then in `Track.titleOrder`. A playlist that could not be read
    /// (nil) is left out. Plain values only, so it runs off the main thread.
    public static func allSongs(library: [Track], playlists: [[Track]?]) -> AllSongs {
        var steps = ReadSteps("all songs", songs: 0)
        steps.place = "off main"
        var start = ContinuousClock.now
        var all = library
        var seen = Set(all.map(\.id))
        for tracks in playlists.compactMap({ $0 }) {
            for track in tracks where seen.insert(track.id).inserted { all.append(track) }
        }
        steps.add("merge", since: start)
        start = .now
        let lines = [OutsideAlbum.countLine(all), LibraryJoin.countLine(all)]
        steps.add("counts", since: start)
        start = .now
        let ordered = Track.titleOrder(all)
        steps.add("order", since: start)
        steps.songs = all.count
        return AllSongs(tracks: ordered, seen: seen.count, lines: lines, steps: steps)
    }
}
