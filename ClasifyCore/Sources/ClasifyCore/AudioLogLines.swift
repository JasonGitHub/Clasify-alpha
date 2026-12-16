/// CLA-321, CLA-325 (log only, Jason OK 11:13 JST 12-15): the play log lines about the audio
/// session, the player's interrupted status, the network and a failed start. Built here so the
/// tests can check them. Only kinds, counts and times: no names, no IDs, no free error text.
public enum AudioLogLines {
    static func yesNo(_ value: Bool?) -> String { value.map { $0 ? "yes" : "no" } ?? "-" }

    /// `AVAudioSession.interruptionNotification`, type began.
    public static func interruptionBegan(reason: String?, wasSuspended: Bool?) -> String {
        "audio interruption began: reason \(reason ?? "-"), was suspended \(yesNo(wasSuspended))"
    }

    /// `AVAudioSession.interruptionNotification`, type ended.
    public static func interruptionEnded(shouldResume: Bool) -> String {
        "audio interruption ended: should resume \(yesNo(shouldResume))"
    }

    /// `AVAudioSession.routeChangeNotification`: the reason and the output port types only.
    public static func routeChanged(reason: String, outputs: [String]) -> String {
        "audio route changed: reason \(reason), outputs \(outputs.isEmpty ? "none" : outputs.joined(separator: ", "))"
    }

    /// The session facts that go with the lines below.
    public static func session(category: String, otherAudio: Bool) -> String {
        "category \(category), other audio \(yesNo(otherAudio))"
    }

    /// Our own `setActive(true)` (the wheel's volume reading). `error` is "domain code".
    public static func setActive(why: String, error: String?, session: String) -> String {
        "our audio session on (\(why)): \(error.map { "error \($0)" } ?? "ok"), \(session)"
    }

    /// The player's status went to or left `.interrupted`.
    public static func interrupted(_ now: Bool, status: String, session: String) -> String {
        (now ? "player interrupted" : "player no longer interrupted, status \(status)") + ": \(session)"
    }

    /// A `play()` or a skip returned with no error, and the next poll still saw `.interrupted`.
    public static func stillInterrupted(after call: String, session: String) -> String {
        "\(call) returned ok but the player is still interrupted: \(session)"
    }

    /// `NWPathMonitor`'s last path. `interface` is wifi, cellular, wired, other or none.
    /// CLA-321 study 2: and whether the path has IPv4, IPv6 and DNS.
    public static func network(satisfied: Bool, interface: String, constrained: Bool, expensive: Bool,
                               ipv4: Bool, ipv6: Bool, dns: Bool) -> String {
        "network \(satisfied ? "satisfied" : "unsatisfied") \(interface), constrained \(yesNo(constrained)), expensive \(yesNo(expensive)), "
            + "ipv4 \(yesNo(ipv4)), ipv6 \(yesNo(ipv6)), dns \(yesNo(dns))"
    }

    /// CLA-321 study 2: the path changed after the first one (`network` text).
    public static func networkChanged(_ network: String) -> String { "\(network) (changed)" }

    /// CLA-321 study 2: whether the app is on the screen, and how long since it last came back.
    public static func app(active: Bool?, sinceReturnMs: Int?) -> String {
        "app active \(yesNo(active)), " + (sinceReturnMs.map { "back \($0) ms ago" } ?? "no return yet")
    }

    /// When the player starts to prepare a new queue.
    public static func prepareStart(load: Int, readsInFlight: Int, rereadMs: Int?, network: String?, app: String? = nil,
                                    checkInFlight: Bool? = nil) -> String {
        "player load \(load) prepare start: catalog reads in flight \(readsInFlight), "
            + (rereadMs.map { "last library reread started \($0) ms ago" } ?? "no library reread yet") + ", \(network ?? "network unknown")"
            + (app.map { ", \($0)" } ?? "")
            + (checkInFlight.map { ", check after a failed start in flight \(yesNo($0))" } ?? "")
    }

    /// A failed start: how long the prepare ran, and the error's kind only (no text).
    /// CLA-321 study 2: and the error's kind (`StartFailKind`), never its text.
    public static func startFailed(load: Int, ms: Int, domain: String, code: Int, keys: [String],
                                   underlying: (domain: String, code: Int)?, kind: StartFailKind) -> String {
        "player load \(load) start failed after \(ms) ms: \(domain) \(code), info keys "
            + (keys.isEmpty ? "none" : keys.sorted().joined(separator: ",")) + ", underlying "
            + (underlying.map { "\($0.domain) \($0.code)" } ?? "none") + ", kind \(kind.rawValue)"
    }

    /// CLA-321 study 2: the one timed catalog read for the same song, after a failed start.
    public static func probe(load: Int, ms: Int, outcome: ProbeOutcome) -> String {
        "player load \(load) check after the failed start: catalog read \(outcome.text), \(ms) ms"
    }

    /// CLA-321 study 2: whether the started song is in the library, and downloaded (nil = not known).
    public static func song(load: Int, library: Bool?, downloaded: Bool?) -> String {
        "player load \(load) song: library \(yesNo(library)), downloaded \(yesNo(downloaded))"
    }

    /// CLA-344: a Play (resume) of the paused queue: whether the player was prepared, its status,
    /// the last audio interruption's end and "should resume", and what ran beside it.
    public static func resume(prepared: Bool, status: String, interruptionEndedMs: Int?, shouldResume: Bool?,
                              readsInFlight: Int, network: String?) -> String {
        "player play: prepared \(yesNo(prepared)), status \(status), "
            + (interruptionEndedMs.map { "interruption ended \($0) ms ago, should resume \(yesNo(shouldResume))" } ?? "no interruption yet")
            + ", catalog reads in flight \(readsInFlight), \(network ?? "network unknown")"
    }

    /// CLA-344: `play()` came back (no error), and the status then.
    public static func playReturned(ms: Int, status: String) -> String {
        "player play() returned after \(ms) ms, status \(status)"
    }

    /// CLA-344: what `PlayMoveWatch` found.
    public static func playMove(_ verdict: PlayMoveWatch.Verdict, status: String) -> String {
        switch verdict {
        case let .moved(ms): "player play: time moved after \(ms) ms"
        case .noMove: "player play: no time move within \(Int(PlayMoveWatch.limit * 1000)) ms, status \(status)"
        }
    }

    /// `MPMediaLibraryDidChange`: how long after the last one, and the library's own change time.
    public static func libraryChanged(sinceLastMs: Int?, modifiedAgoMs: Int?) -> String {
        "media library changed, " + (sinceLastMs.map { "\($0) ms after the last" } ?? "first")
            + ", library modified " + (modifiedAgoMs.map { "\($0) ms ago" } ?? "-")
    }
}

/// CLA-321 study 2: the kind of a failed start, from the `NSDebugDescription` texts of the error
/// and its underlying error, as developers report them (Apple documents none). Only the kind
/// goes to the log, never the text.
public enum StartFailKind: String, Sendable {
    case timedOut, failedToPrepare, interruptedByQueue, noQueue, noServer, other

    /// The kind of the first text that has one: pass the underlying error's text first, it says more.
    public static func of(_ texts: [String?]) -> StartFailKind {
        for text in texts.compactMap({ $0?.lowercased() }) {
            if text.contains("timed out") { return .timedOut }
            if text.contains("interrupted by another queue") { return .interruptedByQueue }
            if text.contains("no target descriptor") { return .noQueue }
            if text.contains("remoteobject") || text.contains("nil server") || text.contains("did not pong") { return .noServer }
            if text.contains("failed to prepare") || text.contains("prepare queue failed") || text.contains("prepare to play failed")
                || text.contains("preparetoplay failed") { return .failedToPrepare }
        }
        return .other
    }
}

/// CLA-321 study 2: what the timed catalog read after a failed start found.
public enum ProbeOutcome: Equatable, Sendable {
    case found, notFound, noCatalogID
    case error(domain: String, code: Int)

    var text: String {
        switch self {
        case .found: "found"
        case .notFound: "not found"
        case .noCatalogID: "not run, no catalog ID"
        case let .error(domain, code): "error \(domain) \(code)"
        }
    }
}

/// CLA-321 study 2: the check after a failed start runs once per failed load, never twice.
public struct OncePerLoad: Sendable {
    private var done: Set<Int> = []
    public init() {}
    /// True the first time for `load`, then false.
    public mutating func first(_ load: Int) -> Bool { done.insert(load).inserted }
}

/// CLA-344 (log only): after a Play, when the song's time first moves, or that it did not move
/// within `limit`. It only reads the time; a pause, a new load or a stop ends it with no line.
public struct PlayMoveWatch: Sendable {
    public static let limit: Double = 5
    /// A move smaller than this is the same place.
    static let step: Double = 0.2
    public enum Verdict: Equatable, Sendable { case moved(ms: Int), noMove }

    public let load: Int
    let start: Double, at: Double

    /// `time` is the song's time at the Play, `at` the clock (seconds), `load` the queue's load.
    public init(load: Int, time: Double, at: Double) {
        self.load = load; start = time; self.at = at
    }

    /// Whether the watch still counts: the person still wants play, the same load, not stopped.
    public func holds(load now: Int, wantsPlay: Bool, stopped: Bool) -> Bool {
        wantsPlay && !stopped && now == load
    }

    /// The verdict at a poll, or nil to wait.
    public func check(time: Double, at now: Double) -> Verdict? {
        if abs(time - start) >= Self.step { return .moved(ms: Int(((now - at) * 1000).rounded())) }
        return now - at >= Self.limit ? .noMove : nil
    }
}

/// CLA-352 (log only): the kind of song that each queue entry plays, by the shape of its MusicKit
/// ID: "L" a library ID ("i." first), "C" digits only with catalog length (9 or more), "S" digits
/// only and shorter (build 109: playlist-only songs carried 4-digit IDs), "O" another ID. Lower
/// case ("l", "c", "s", "o") = the same shape, for a song that only a playlist has (not in the
/// library's Songs list). "-" = an entry with no song yet. Kinds and counts only: no IDs, no names.
public enum QueueKinds {
    /// At most this many letters in a line; the counts cover all entries.
    public static let shown = 40
    /// Digits-only IDs this long or longer have the length of a catalog ID (9-10 digits).
    public static let catalogLength = 9

    /// The letter for one entry; `id` is nil for an entry with no song.
    public static func kind(_ id: String?, playlistOnly: Bool = false) -> Character {
        guard let id else { return "-" }
        let shape: Character
        if id.hasPrefix("i.") { shape = "L" }
        else if !id.isEmpty && id.allSatisfy(\.isASCII) && id.allSatisfy(\.isNumber) { shape = id.count >= catalogLength ? "C" : "S" }
        else { shape = "O" }
        return playlistOnly ? Character(shape.lowercased()) : shape
    }

    /// For example "lLso- (in Songs: L 1, C 0, S 0, O 0; playlist only: l 1, c 0, s 1, o 1; no song 1)".
    public static func line(_ kinds: [Character]) -> String {
        func count(_ letter: Character) -> Int { kinds.filter { $0 == letter }.count }
        let letters = kinds.isEmpty ? "none" : String(kinds.prefix(shown)) + (kinds.count > shown ? "+\(kinds.count - shown)" : "")
        return "\(letters) (in Songs: L \(count("L")), C \(count("C")), S \(count("S")), O \(count("O")); "
            + "playlist only: l \(count("l")), c \(count("c")), s \(count("s")), o \(count("o")); no song \(count("-")))"
    }

    /// "n of m with an ID we added": how many entries carry an ID of a song that this load queued.
    public static func ours(_ ids: [String?], added: Set<String>) -> String {
        let songs = ids.compactMap { $0 }
        return "\(songs.filter(added.contains).count) of \(songs.count) with an ID we added"
    }

    /// "n of m match a song of this list by keys": entries whose song matches one of this load's
    /// songs by its keys (ID, catalog ID, ISRC, then title with artist), whatever ID it carries.
    public static func matched(_ matched: Int, of entries: Int) -> String {
        "\(matched) of \(entries) match a song of this list by keys"
    }
}

/// CLA-312 (log only): the lines around a lock card update, to see whether an update that the app
/// sends while in the background lands on the card. No song names: places and counts only.
public enum LockCardLog {
    /// What changed since the content last sent: "song", "play", "cover", "look", "time", joined
    /// with "+" in that order; "none" if nothing.
    public static func reason(song: Bool, play: Bool, cover: Bool, look: Bool, time: Bool) -> String {
        let parts = [(song, "song"), (play, "play"), (cover, "cover"), (look, "look"), (time, "time")].filter(\.0).map(\.1)
        return parts.isEmpty ? "none" : parts.joined(separator: "+")
    }

    /// `UIApplication.backgroundTimeRemaining` in whole seconds; "max" while the app is in front
    /// (iOS gives the largest Double then).
    public static func backgroundTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds < 1_000_000 else { return "max" }
        return "\(Int(seconds.rounded())) s"
    }

    /// The line at an update's send. `pressMs`: time since the last lock card press, nil if none.
    /// The app holds no background task of its own (no `beginBackgroundTask`), so it says "none".
    public static func start(reason: String, pressMs: Int?, backgroundTime: String) -> String {
        "lock card update start: reason \(reason), " + (pressMs.map { "last press \($0) ms ago" } ?? "no press yet")
            + ", background time \(backgroundTime), background task none"
    }

    /// The line when `Activity.update` returns: its time, the card's song place and its state.
    public static func returned(ms: Int, song: String, state: String) -> String {
        "lock card update returned in \(ms) ms, content now \(song), state \(state)"
    }
}
