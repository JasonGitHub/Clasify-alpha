import ClasifyCore
import UIKit

/// CLA-226 (Jason 21:31 JST 12-14): Keep Screen On's real brightness. When the myPod screen
/// goes dark (`AppState.backlightDark`), the phone's brightness goes to the lowest over 0.7 s;
/// the first touch brings the person's level back over 0.3 s. Leaving the app (Control Center,
/// a call, the app switcher, the side button) brings it back at once.
///
/// The person's level is kept in memory, and in UserDefaults (`savedKey`) only while dark, so
/// a start after a kill or a crash while dark can set it back. The person's slider is in Control
/// Center, which makes the app inactive first, so their level is back before they move it and
/// their change stays. A change while the app stays in front can only be Auto-Brightness or the
/// system: it is logged, and the saved level still comes back on the touch (CTO on #859), so
/// the phone never stays dim.
@MainActor final class PhoneBacklight {
    /// The saved level, only while dark. The settings store; removed when the level is back.
    static let savedKey = "backlight.saved"
    static let darkLevel: CGFloat = 0
    static let fadeIn = 0.7, fadeOut = 0.3
    /// A level within this of the one we set is ours, not the person's.
    static let ours: CGFloat = 0.02

    private let defaults: UserDefaults
    /// The person's level, while dark and while the light comes back.
    private var saved: CGFloat?
    /// The level we set last, to tell our changes from the person's.
    private var set: CGFloat?
    private var ramp: Task<Void, Never>?
    private var watch: (any NSObjectProtocol)?
    private var checkedStart = false
    /// One log line for a change not ours, each time dark.
    private var movedLogged = false
    /// The screen is dark, or its light is still coming back.
    private(set) var busy = false
    private var dark = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        watch = NotificationCenter.default.addObserver(
            forName: UIScreen.brightnessDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.brightnessChanged() }
        }
    }

    /// The window scene's screen (`UIScreen.main` is deprecated).
    private var screen: UIScreen? {
        UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.screen }.first
    }

    /// Follows the store's dark state: dark ramps down, lit ramps back.
    func follow(dark: Bool) {
        guard dark != self.dark else { return }
        self.dark = dark
        if dark { goDark() } else { light(at: false) }
    }

    /// The app left the front: the person's level at once, with no ramp.
    func leave() {
        dark = false
        light(at: true)
    }

    /// The app is in front. The first time: a level left from a kill or a crash while dark
    /// (or in a fade) is set back, if the screen is still below the saved level.
    func enter() {
        guard !checkedStart else { return }
        checkedStart = true
        guard defaults.object(forKey: Self.savedKey) != nil else { return }
        let level = CGFloat(defaults.double(forKey: Self.savedKey))
        defaults.removeObject(forKey: Self.savedKey)
        // Dark, or killed in a fade (Codex on #861): the level now is below the saved one.
        // At or above it, the person or iOS set a level since; that one stays.
        guard let screen, screen.brightness < level - Self.ours else {
            PlayLog.shared.add("keep screen on: saved brightness not used, the level changed")
            return
        }
        apply(level, on: screen)
        PlayLog.shared.add("keep screen on: brightness back after a stop while dark")
    }

    private func goDark() {
        guard let screen else { return }
        ramp?.cancel()
        // A dark that comes while the light still comes back keeps the first saved level.
        let level = saved ?? screen.brightness
        saved = level
        defaults.set(Double(level), forKey: Self.savedKey)
        busy = true
        movedLogged = false
        PlayLog.shared.add("keep screen on: dark")
        fade(to: Self.darkLevel, over: Self.fadeIn, then: nil)
    }

    private func light(at once: Bool) {
        ramp?.cancel()
        // Nothing saved (never dark, or the person's change won): nothing to set back, and
        // a level left from a stop while dark stays for `enter`.
        guard let level = saved else { busy = dark; return }
        guard let screen else { return end() }
        PlayLog.shared.add("keep screen on: lit")
        if once {
            apply(level, on: screen)
            end()
        } else {
            fade(to: level, over: Self.fadeOut) { [weak self] in self?.end() }
        }
    }

    private func end() {
        ramp = nil
        saved = nil
        busy = dark
        defaults.removeObject(forKey: Self.savedKey)
    }

    /// To `target` in steps of a 60th of a second. Each step goes from the level now, so a
    /// change not ours during the fade (Auto-Brightness) only moves where the rest starts from.
    private func fade(to target: CGFloat, over seconds: Double, then done: (@MainActor () -> Void)?) {
        guard let screen else { return }
        set = screen.brightness  // the fade starts from the level now, whoever set it
        let steps = max(1, Int(seconds * 60))
        ramp = Task { [weak self] in
            for step in 1...steps {
                try? await Task.sleep(for: .seconds(seconds / Double(steps)))
                guard !Task.isCancelled, let self, let screen = self.screen else { return }
                let now = screen.brightness
                if let set = self.set, abs(now - set) > Self.ours { self.moved(from: set, to: now) }
                self.apply(now + (target - now) / CGFloat(steps - step + 1), on: screen)
            }
            guard !Task.isCancelled else { return }
            self?.ramp = nil
            done?()
        }
    }

    private func apply(_ level: CGFloat, on screen: UIScreen) {
        set = level
        screen.brightness = level
    }

    /// A change that is not ours while dark, with the app in front: Auto-Brightness or the
    /// system. The saved level stays. During a fade its own steps come here a step late, so the
    /// fade checks the level itself before each step.
    private func brightnessChanged() {
        guard saved != nil, ramp == nil, let screen, let set else { return }
        guard abs(screen.brightness - set) > Self.ours else { return }
        moved(from: set, to: screen.brightness)
    }

    private func moved(from old: CGFloat, to new: CGFloat) {
        set = new
        guard !movedLogged else { return }
        movedLogged = true
        PlayLog.shared.add(String(format: "keep screen on: brightness moved while dark, from %.2f to %.2f, kept the saved level", old, new))
    }
}
