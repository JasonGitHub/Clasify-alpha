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
    public static func network(satisfied: Bool, interface: String, constrained: Bool, expensive: Bool) -> String {
        "network \(satisfied ? "satisfied" : "unsatisfied") \(interface), constrained \(yesNo(constrained)), expensive \(yesNo(expensive))"
    }

    /// When the player starts to prepare a new queue.
    public static func prepareStart(load: Int, readsInFlight: Int, rereadMs: Int?, network: String?) -> String {
        "player load \(load) prepare start: catalog reads in flight \(readsInFlight), "
            + (rereadMs.map { "last library reread started \($0) ms ago" } ?? "no library reread yet") + ", \(network ?? "network unknown")"
    }

    /// A failed start: how long the prepare ran, and the error's kind only (no text).
    public static func startFailed(load: Int, ms: Int, domain: String, code: Int, keys: [String],
                                   underlying: (domain: String, code: Int)?) -> String {
        "player load \(load) start failed after \(ms) ms: \(domain) \(code), info keys "
            + (keys.isEmpty ? "none" : keys.sorted().joined(separator: ",")) + ", underlying "
            + (underlying.map { "\($0.domain) \($0.code)" } ?? "none")
    }

    /// `MPMediaLibraryDidChange`: how long after the last one, and the library's own change time.
    public static func libraryChanged(sinceLastMs: Int?, modifiedAgoMs: Int?) -> String {
        "media library changed, " + (sinceLastMs.map { "\($0) ms after the last" } ?? "first")
            + ", library modified " + (modifiedAgoMs.map { "\($0) ms ago" } ?? "-")
    }
}
