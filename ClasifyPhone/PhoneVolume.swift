import AVFAudio
import ClasifyAppleMusic
import ClasifyCore
import MediaPlayer
import UIKit

/// CLA-202 (Jason 14:40 JST 12-12, "ok let's do it"): the iPhone's own output volume, for the
/// Now Playing wheel, as `MacVolume` is on the Mac. iOS has no API to set the system volume and
/// MusicKit's `ApplicationMusicPlayer` has no volume, so this uses the common way: an
/// `MPVolumeView` in the window, off screen, whose slider it moves. Because that view is in the
/// window, iOS shows no volume HUD for our changes. The side buttons still work as always: their
/// changes come back through `AVAudioSession.outputVolume` (KVO), so the bar follows them.
///
/// `outputVolume` reports changes only while the audio session is active, so `install()`
/// activates the `.ambient` session (it mixes with other audio and never stops it). Apple
/// frameworks only; nothing is written to disk.
@MainActor final class PhoneVolume: OutputVolume {
    var onChange: (Int) -> Void = { _ in }

    private let view = MPVolumeView(frame: CGRect(x: -200, y: -200, width: 100, height: 40))
    private var observation: NSKeyValueObservation?
    private var foreground: NSObjectProtocol?
    private var listening = false

    private var session: AVAudioSession { .sharedInstance() }

    init() {
        view.alpha = 0.01  // not hidden and not alpha 0: iOS would show its HUD then
        view.isUserInteractionEnabled = false
    }

    /// Puts the hidden view in `window` and makes the session active, once the app's scene is
    /// active. Before this, writes do nothing and reads give the last known volume.
    func install(in window: UIWindow?) {
        if let window, view.superview !== window { window.addSubview(view) }
        activate("start")  // a failure leaves only the button changes unheard
        if foreground == nil {
            // Back from the background: the session may have stopped, and the buttons may
            // have changed the volume while it was off.
            foreground = NotificationCenter.default.addObserver(
                forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                // The queue is .main, so this runs on the main actor.
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.activate("app active")
                    self.report()
                }
            }
        }
        report()
    }

    /// The session on, as before; CLA-325 (log only): one play log line with the result.
    private func activate(_ why: String) {
        var failure: String?
        do { try session.setActive(true) } catch { let ns = error as NSError; failure = "\(ns.domain) \(ns.code)" }
        PlayLog.shared.add(AudioLogLines.setActive(why: why, error: failure, session: AudioSessionLog.facts()))
    }

    // MARK: OutputVolume

    func start() {
        guard !listening else { return }
        listening = true
        // KVO calls on the thread that changed the value; the report goes to the main actor.
        observation = session.observe(\.outputVolume, options: [.new]) { @Sendable [weak self] _, change in
            guard let value = change.newValue else { return }
            let percent = Self.percent(value)
            Task { @MainActor [weak self] in
                guard let self, self.listening else { return }
                self.onChange(percent)
            }
        }
        report()
    }

    func stop() {
        listening = false
        observation?.invalidate()
        observation = nil
    }

    func read() -> Int? { Self.percent(session.outputVolume) }

    func write(_ percent: Int) {
        guard view.superview != nil, let slider = view.subviews.compactMap({ $0 as? UISlider }).first else { return }
        slider.setValue(Float(min(max(percent, 0), 100)) / 100, animated: false)
        slider.sendActions(for: .valueChanged)  // the view sets the system volume on this action
    }

    private func report() {
        guard listening, let percent = read() else { return }
        onChange(percent)
    }

    private nonisolated static func percent(_ volume: Float) -> Int { Int((volume * 100).rounded()) }
}
