/// CLA-355 (CTO's call 12-16, Jason "you tell me"): right after `play()` returned, MusicKit says
/// "paused" for up to ~1.5 s before "playing". The iPhone's Apple Music poll reports "playing"
/// in that time, so the play mark (and the lock card) does not flip to pause and back.
/// Pure: the engine gives the poll's status, its load, its own wants and its clock (seconds).
public struct StartPlayingHold: Sendable {
    /// The longest the poll reports "playing" for a "paused" status after `play()` returned.
    public static let limit: Double = 3

    public enum Status: Equatable, Sendable { case playing, paused, other }
    public enum Verdict: Equatable, Sendable {
        /// Report "playing" for this poll.
        case reportPlaying
        /// The hold is over: report the status as it is.
        case over
        /// The cap ended the hold with the status still "paused" (`ms` since `play()` returned).
        case timedOut(ms: Int)
    }

    public let load: Int
    let at: Double

    /// `load` is the queue's load whose `play()` returned at clock `at`.
    public init(load: Int, at: Double) {
        self.load = load; self.at = at
    }

    public func check(_ status: Status, load now: Int, wantsPlay: Bool, stopped: Bool, at clock: Double) -> Verdict {
        guard now == load, wantsPlay, !stopped, status == .paused else { return .over }
        let held = clock - at
        return held < Self.limit ? .reportPlaying : .timedOut(ms: Int((held * 1000).rounded()))
    }
}
