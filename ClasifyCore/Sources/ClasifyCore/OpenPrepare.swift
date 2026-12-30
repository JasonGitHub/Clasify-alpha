/// CLA-438 way C (Jason's OK 14:54 JST 2026-12-30): when the app opens and the last run's song
/// shows paused, the player prepares it once, before Play is pressed. Nothing plays until Play.
///
/// The rules only: when it runs, what a Play then does with it, and its log lines. The player
/// gives the work itself (its queue and Apple's prepare) as a closure, so tests give a slow one.
@MainActor public final class OpenPrepare {
    public struct Song: Equatable, Sendable {
        public let track: String, list: String?
        public init(track: String, list: String?) { (self.track, self.list) = (track, list) }
    }

    /// Why it does not run. The raw value is the log line's word.
    public enum Block: String, Sendable {
        case switchOff = "test switch off"
        case notInFront = "app not in front"
        case otherSound = "another app plays sound"
        case offline = "downloaded songs only"
        case loaded = "a song was loaded first"
        case tried = "tried before"
    }

    /// How the player reached "playing" with no Play from us.
    public enum Outside: Equatable, Sendable { case pause, adopt }

    /// How the first Play of the run used it, for the "press to playing" line.
    public private(set) var used = "none"

    private var tried = false
    private var held: (song: Song, work: Task<Bool, Never>)?
    /// The work that may still touch the player: each new hold, and each end of one, changes it.
    private var turn = 0
    private var readyAt: ContinuousClock.Instant?
    private var claimed = false
    private let log: PlayLog

    public init(log: PlayLog = .shared) { self.log = log }

    /// The test switch: half of the app starts prepare, the other half do not, so one phone shows
    /// both. By the start's second, so nothing is stored.
    public nonisolated static func on(atSecond second: Int) -> Bool { second.isMultiple(of: 2) }

    /// Runs `prepare` for `song`, once per run. `prepare` answers whether the player is ready. It
    /// asks `live` after each wait, and must not touch the player once that is false.
    public func begin(_ song: Song, blocked: Block?,
                      prepare: @escaping @MainActor (_ live: @escaping @MainActor () -> Bool) async -> Bool) {
        if let block = tried ? .tried : blocked {
            tried = true
            return log.add("open prepare: skipped, \(block.rawValue)")
        }
        tried = true
        turn += 1
        let mine = turn, started = ContinuousClock.now
        log.add("open prepare: started")
        let work = Task { [weak self] in
            let ok = await prepare { self?.turn == mine }
            guard let self, self.turn == mine else { return false }
            self.log.add("open prepare: \(ok ? "ready" : "failed") in \(PlayLog.ms(since: started)) ms")
            if ok { self.readyAt = .now } else { self.held = nil }
            return ok
        }
        held = (song, work)
    }

    /// Something is held and no Play took it.
    public var isHeld: Bool { held != nil && !claimed }

    /// A load of `song` starts. Nil: it loads as always. Else it waits for the answer, which is
    /// true when the player holds the song ready to play. `good` is asked last: the player says
    /// whether its queue is still the prepared one. A load of another song ends the hold.
    public func claim(_ song: Song, good: @escaping @MainActor () -> Bool) -> (@MainActor () async -> Bool)? {
        guard let held else { return nil }
        guard !claimed, held.song == song else {
            if !claimed { log.add("open prepare: not used, another song"); used = "not used" }
            end()
            return nil
        }
        claimed = true
        let mine = turn, asked = ContinuousClock.now
        let before = readyAt.map { PlayLog.ms(since: $0) }
        return { [weak self] in
            let ok = await held.work.value
            guard let self, self.turn == mine else { return false }
            let usable = ok && good()
            if !usable {
                self.used = "not used"
                self.log.add("open prepare: not used, " + (ok ? "not ready any more" : "it failed"))
            } else if let before {
                self.used = "ready"
                self.log.add("open prepare: used, ready \(before) ms before Play")
            } else {
                self.used = "joined"
                self.log.add("open prepare: used, Play waited \(PlayLog.ms(since: asked)) ms for it")
            }
            self.end()
            return usable
        }
    }

    /// The player stops (a sign-out, another account). True when it held something to stop.
    @discardableResult public func drop() -> Bool {
        guard held != nil else { return false }
        log.add("open prepare: dropped")
        end()
        return true
    }

    private func end() {
        turn += 1
        (held, readyAt, claimed) = (nil, nil, false)
    }

    /// The held song plays and nobody pressed Play in the app. Right after the prepare, the player
    /// started it by itself: pause. Later, someone pressed Play outside the app (the lock screen,
    /// headphones): the app takes it as its own Play.
    public nonisolated static func outside(msSinceReady ms: Int) -> Outside { ms < 3000 ? .pause : .adopt }

    /// Milliseconds since the held song got ready, nil when none is held ready.
    public var readyMs: Int? { isHeld ? readyAt.map { PlayLog.ms(since: $0) } : nil }
}
