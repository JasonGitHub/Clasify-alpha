import ClasifyCore
import Foundation
import Network
#if os(iOS)
import AVFoundation
#endif

/// CLA-321 (log only, Jason OK 11:13 JST 12-15): the last network path that `NWPathMonitor`
/// saw, for the player's "prepare start" line. It only reads; started once, never stopped.
@MainActor public final class NetworkPathLog {
    public static let shared = NetworkPathLog()
    /// `AudioLogLines.network`, or nil before the first path.
    public private(set) var line: String?
    /// CLA-365 (log only): whether the last path was satisfied, or nil before the first path.
    public private(set) var satisfied: Bool?
    /// Offline main menu: the last path is in Low Data Mode (`NWPath.isConstrained`); nil before one.
    public private(set) var constrained: Bool?
    /// CLA-365 (log only): called with each path's `satisfied`, the first path too.
    public var onPath: (@MainActor (Bool) -> Void)?
    private var monitor: NWPathMonitor?
    /// CLA-367: no catalog asks while the path is unsatisfied (`AppleMusicReads`). Phone only:
    /// the Mac never starts the monitor, so its gate always asks.
    var gate = NetworkGate()
    /// CLA-367: the network came back after a skipped catalog ask: the lists read again.
    public var onBack: (@MainActor () -> Void)?

    public func start() {
        guard monitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { path in
            // Only plain values leave the monitor's queue.
            let kinds: [(NWInterface.InterfaceType, String)] = [(.wifi, "wifi"), (.cellular, "cellular"), (.wiredEthernet, "wired")]
            let interface = kinds.first { path.usesInterfaceType($0.0) }?.1 ?? (path.availableInterfaces.isEmpty ? "none" : "other")
            let ok = path.status == .satisfied
            let text = AudioLogLines.network(satisfied: ok, interface: interface,
                                             constrained: path.isConstrained, expensive: path.isExpensive,
                                             ipv4: path.supportsIPv4, ipv6: path.supportsIPv6, dns: path.supportsDNS)
            let constrained = path.isConstrained
            Task { @MainActor in NetworkPathLog.shared.seen(text, satisfied: ok, constrained: constrained) }
        }
        monitor.start(queue: DispatchQueue(label: "clasify.network-path"))
        self.monitor = monitor
    }

    /// CLA-321 study 2: a line when the path differs from the last one (not for the first).
    private func seen(_ text: String, satisfied ok: Bool, constrained low: Bool) {
        if let line, line != text { PlayLog.shared.add(AudioLogLines.networkChanged(text)) }
        line = text
        satisfied = ok
        constrained = low
        onPath?(ok)
        if gate.path(satisfied: ok) { onBack?() }  // CLA-367
    }
}

/// CLA-321 study 2 (log only): whether the app is on the screen and when it last came back,
/// for the player's "prepare start" line. The phone app tells it each scene phase.
@MainActor public final class AppActiveLog {
    public static let shared = AppActiveLog()
    private var active: Bool?
    private var lastReturn: ContinuousClock.Instant?

    public func phase(active now: Bool) {
        if now && active == false { lastReturn = .now }
        active = now
    }

    /// `AudioLogLines.app`.
    var line: String { AudioLogLines.app(active: active, sinceReturnMs: lastReturn.map { PlayLog.ms(since: $0) }) }
}

/// CLA-344 (log only): when the last audio interruption ended and whether it said "resume",
/// for the player's Play line. Never set on the Mac (no interruptions there).
@MainActor public final class InterruptionLog {
    public static let shared = InterruptionLog()
    private(set) var lastEnded: (at: ContinuousClock.Instant, shouldResume: Bool)?

    func ended(shouldResume: Bool) { lastEnded = (.now, shouldResume) }
}

#if os(iOS)
/// CLA-325 (log only, Jason OK 11:13 JST 12-15): the app's audio session in the play log. The
/// observers only read: no `setActive`, no category change, no resume.
@MainActor public enum AudioSessionLog {
    private static var observers: [any NSObjectProtocol] = []

    /// The session facts for a line: category and whether other audio plays.
    public nonisolated static func facts() -> String {
        let session = AVAudioSession.sharedInstance()
        return AudioLogLines.session(category: session.category.rawValue, otherAudio: session.isOtherAudioPlaying)
    }

    /// Starts the interruption and route change lines, once.
    public static func start() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
            let info = note.userInfo ?? [:]
            PlayLog.shared.add(interruptionLine(info))
            if let ended = endedShouldResume(info) {  // CLA-344 (log only)
                MainActor.assumeIsolated { InterruptionLog.shared.ended(shouldResume: ended) }  // queue .main
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { note in
            let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            let outputs = AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portType.rawValue)  // types only, no names
            PlayLog.shared.add(AudioLogLines.routeChanged(reason: raw.map(routeReason) ?? "-", outputs: outputs))
        })
    }

    /// For an "ended" notice: whether it says the audio should resume. Nil for "began".
    private nonisolated static func endedShouldResume(_ info: [AnyHashable: Any]) -> Bool? {
        guard (info[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init) == .ended else { return nil }
        let options = AVAudioSession.InterruptionOptions(rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
        return options.contains(.shouldResume)
    }

    private nonisolated static func interruptionLine(_ info: [AnyHashable: Any]) -> String {
        let type = (info[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap { AVAudioSession.InterruptionType(rawValue: $0) }
        if type == .ended {
            let options = AVAudioSession.InterruptionOptions(rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            return AudioLogLines.interruptionEnded(shouldResume: options.contains(.shouldResume))
        }
        let reason = (info[AVAudioSessionInterruptionReasonKey] as? UInt).map(interruptionReason)
        // The key's constant is deprecated (iOS 14.5); its value still comes. Read by its name.
        let suspended = info["AVAudioSessionInterruptionWasSuspendedKey"] as? Bool
        return AudioLogLines.interruptionBegan(reason: reason, wasSuspended: suspended)
    }

    private nonisolated static func interruptionReason(_ raw: UInt) -> String {
        guard let reason = AVAudioSession.InterruptionReason(rawValue: raw) else { return "raw \(raw)" }
        switch reason {
        case .default: return "default"
        case .builtInMicMuted: return "builtInMicMuted"
        case .routeDisconnected: return "routeDisconnected"
        default: return "raw \(raw)"  // the other cases are deprecated or newer than iOS 18
        }
    }

    private nonisolated static func routeReason(_ raw: UInt) -> String {
        guard let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return "raw \(raw)" }
        switch reason {
        case .newDeviceAvailable: return "newDeviceAvailable"
        case .oldDeviceUnavailable: return "oldDeviceUnavailable"
        case .categoryChange: return "categoryChange"
        case .override: return "override"
        case .wakeFromSleep: return "wakeFromSleep"
        case .noSuitableRouteForCategory: return "noSuitableRouteForCategory"
        case .routeConfigurationChange: return "routeConfigurationChange"
        default: return "raw \(raw)"
        }
    }
}
#endif
