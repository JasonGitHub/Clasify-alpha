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
