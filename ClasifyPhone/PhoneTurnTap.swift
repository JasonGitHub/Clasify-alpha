import ClasifyCore
import QuartzCore
import UIKit

/// CLA-462 (Jason's "go" 01:42 JST 1-1): plays the light tap of Now Playing's icons once the app has turned
/// on its side, or back. `SideTurnTap` (Core) says which turns tap. The window's new shape comes as
/// iOS starts its turn animation, so the tap waits for that animation to end: the new screen has landed.
@MainActor final class PhoneTurnTap {
    /// The longest wait for the animation to show up, and for it to end.
    private static let startWait = 0.1, turnWait = 1.0

    static let shared = PhoneTurnTap()

    var gate = SideTurnTap()
    /// Plays the light tap (`PhoneHaptics.iconTap`); set by `PhoneModel`.
    var tap: @MainActor () -> Void = {}
    private var landing: Task<Void, Never>?

    /// The store has the window's new shape; it was `old`.
    func turned(from old: PhoneScreen, in state: AppState) {
        guard old != state.phoneScreen else { return }
        landing?.cancel()  // turned again before it landed: only the last turn taps
        landing = nil
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let display = DisplayKind(shortSide: PhoneOrientation.displayShortSide(scene))
        let word = "\(old) to \(state.phoneScreen)"
        guard gate.taps(from: old, in: state, display: display, at: Dependencies.live.now()) else {
            return PlayLog.shared.add("turn tap: none (\(word))")
        }
        land(word)
    }

    /// CLA-463: the scene's geometry or size was read (`PhoneDevice.shape`). A flip from one side to
    /// the other keeps the window's size; only iOS's name for the way changes.
    func way(_ scene: UIWindowScene?, in state: AppState) {
        let new = InnerTurnState.wideWay(scene)
        let display = DisplayKind(shortSide: PhoneOrientation.displayShortSide(scene))
        guard gate.flips(to: new, in: state, display: display, at: Dependencies.live.now()) else { return }
        land("side to side, \(new)")
    }

    /// Taps when the turn animation that starts now has ended.
    private func land(_ word: String) {
        landing?.cancel()
        let began = CACurrentMediaTime()
        landing = Task { @MainActor [weak self] in
            var seen = false
            while !Task.isCancelled {
                let on = CACurrentMediaTime() - began, runs = PhoneFoldCover.turnRuns()
                if runs { seen = true }
                if on >= Self.turnWait || (!runs && (seen || on >= Self.startWait)) { break }
                try? await Task.sleep(for: .milliseconds(8))
            }
            guard !Task.isCancelled, let self else { return }
            self.landing = nil
            guard self.gate.lands else { return PlayLog.shared.add("turn tap: none, the app left (\(word))") }
            self.tap()
            PlayLog.shared.add("turn tap: \(word), \(Int((CACurrentMediaTime() - began) * 1000)) ms after iOS told it"
                               + (seen ? "" : ", no turn animation seen"))
        }
    }
}
