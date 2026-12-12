/// CLA-238: setting Apple Music's `playbackTime` holds its thread 1-6 s on a far seek (build 26
/// log, Jason 02:20 JST 12-13). On the main actor that froze the wheel and the screen. The owner
/// runs each set on a detached task, so the main actor never waits for it. At most one set runs;
/// asks that come during it keep only the newest, which runs when the set ends.
@MainActor
public final class SeekOwner {
    /// A set is running off the main actor. The player's reads can wait for it too, so the
    /// poll reads nothing then.
    public private(set) var busy = false
    /// The newest ask that came while a set ran.
    public private(set) var pending: Double?
    private let set: @Sendable (Double) -> Void
    private let allow: (Double) -> Bool
    private let done: (_ target: Double, _ ms: Int, _ dropped: Bool) -> Void
    /// A load, stop or skip came while the set ran: its end is reported as dropped.
    private var dropped = false

    /// `set` runs off the main actor. `allow` runs on the main actor before each set, with no
    /// set running, and can refuse it. `done` runs on the main actor after each set.
    public init(
        set: @escaping @Sendable (Double) -> Void,
        allow: @escaping (Double) -> Bool = { _ in true },
        done: @escaping (_ target: Double, _ ms: Int, _ dropped: Bool) -> Void
    ) {
        self.set = set
        self.allow = allow
        self.done = done
    }

    /// Sets the time now, or after the set that runs.
    public func send(_ target: Double) {
        if busy { pending = target } else { start(target) }
    }

    /// Drops the waiting ask. A set that runs cannot stop, so its end is reported as dropped.
    public func drop() {
        pending = nil
        if busy { dropped = true }
    }

    private func start(_ target: Double) {
        guard allow(target) else { return }
        busy = true
        dropped = false
        let set = set, began = ContinuousClock.now
        Task { [weak self] in
            await Task.detached { set(target) }.value
            self?.finished(target, ms: PlayLog.ms(since: began))
        }
    }

    private func finished(_ target: Double, ms: Int) {
        busy = false
        let wasDropped = dropped
        dropped = false
        done(target, ms, wasDropped)
        if let next = pending {
            pending = nil
            start(next)
        }
    }
}

/// CLA-238: what the poll does after a jump. Build 26 showed that a far jump can end the queue:
/// the player then has no entry and is paused or stopped, and later jumps go to no song.
public struct JumpWatch: Sendable {
    public enum Verdict: Equatable, Sendable {
        /// Look again at the next poll.
        case wait
        /// The jump is over: it reached its target, another song plays, or 10 s passed.
        case done
        /// The song was lost: build its queue again and jump once more.
        case recover
        /// The song was lost again after that: playback failed.
        case fail
    }

    public let target: Double
    /// The song that the jump was for, by our store ID.
    public let track: String?
    /// The song's length in seconds, when the entry gave one.
    public let length: Double?
    /// This jump is the one more try after a lost song.
    public let retried: Bool
    public let at: ContinuousClock.Instant

    public init(target: Double, track: String?, length: Double?, retried: Bool, at: ContinuousClock.Instant = .now) {
        self.target = target
        self.track = track
        self.length = length
        self.retried = retried
        self.at = at
    }

    /// A jump to the last `endGap` seconds can end the song in the normal way.
    public static let endGap = 5.0

    /// `lost`: the player has no entry now, or it stopped. `now`: our store ID of its entry.
    public func check(lost: Bool, now: String?, time: Double, ms: Int) -> Verdict {
        if lost {
            if let length, target >= length - Self.endGap { return .done }  // the song ended there
            return retried ? .fail : .recover
        }
        if now != track || abs(time - target) < 1 || ms > 10_000 { return .done }
        return .wait
    }
}
