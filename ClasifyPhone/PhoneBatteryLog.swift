import ClasifyCore
import ClasifyShell
import UIKit

/// CLA-226 (log only): play log lines to measure battery use per screen state. A line at the
/// start, at each change of the app's state, at each change of the charge state, and every 5
/// minutes from the app's 250 ms ticker. The ticker runs only while the app runs: in the
/// background only while music plays. A paused app in the background is suspended and writes
/// nothing; the next line shows the gap. No "locked" value: iOS gives no simple, honest one
/// (the protected-data notices need a passcode and come late), so the app's state stands in.
@MainActor
final class PhoneBatteryLog {
    private weak var store: Store?
    /// Play log memory line: the cover counts; given at `start`, before the first line.
    private var artwork: ArtworkLoader?
    private var last: Double?
    private var observer: NSObjectProtocol?

    init(store: Store) { self.store = store }

    /// The first line, when the battery reading runs (`PhoneBattery` turns it on).
    func start(artwork: ArtworkLoader) {
        guard last == nil else { return }
        self.artwork = artwork
        write("start")
        observer = NotificationCenter.default.addObserver(
            forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // The queue is .main, so this runs on the main actor.
            MainActor.assumeIsolated { self?.write("charge") }
        }
    }

    /// From the ticker: a line when the last one is 5 minutes old.
    func tick() {
        if BatteryLine.due(now: Dependencies.live.now(), last: last) { write("5 min") }
    }

    /// The app's state changed (`active`, `inactive`, `background`).
    func appState(_ name: String) {
        guard last != nil else { return }
        write("app \(name)")
    }

    private func write(_ why: String) {
        last = Dependencies.live.now()
        let battery = PhoneBattery.read()
        let app = switch UIApplication.shared.applicationState {
        case .active: "active"
        case .inactive: "inactive"
        case .background: "background"
        @unknown default: "other"
        }
        let screen = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
        PlayLog.shared.add(BatteryLine.line(
            level: battery?.level, charging: battery?.charging ?? false, onPower: battery?.onPower ?? false,
            app: app, brightness: screen.map { Double($0.brightness) },
            lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
            playing: store?.state.isPlaying ?? false, why: why))
        if let artwork { PhoneMemory.log(MemoryLine.battery(why), artwork: artwork) }  // play log: memory line with each battery line
    }
}
