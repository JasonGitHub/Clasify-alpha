#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import UIKit

/// #1267 (CTO, log only): one play log line when hand mode (`-FakeMusic`) first becomes active,
/// so a hand run in Xcode shows what the app starts with: the window and its display, the store's
/// shape and album screen answers, and the screens on the stack. Fixed words and numbers only
/// (screens by `Screen.eventName`, never a list or album ID). Simulator Debug builds only.
@MainActor enum SimHandLaunchLog {
    private static var done = false

    static func once(_ store: Store) {
        guard !done else { return }
        done = true
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene?.windows.first?.bounds.size ?? .zero
        let s = store.state
        PlayLog.shared.add("hand launch: window \(Int(window.width.rounded())) x \(Int(window.height.rounded())) pt"
                           + ", display \(Int(PhoneOrientation.displayShortSide(scene).rounded())) pt"
                           + (PhoneOrientation.nativeWide(scene) ? ", natively wide" : ", natively tall")
                           + ", phoneScreen \(s.phoneScreen), sidewaysAllowed \(s.sidewaysAllowed), innerLook \(s.innerLook)"
                           + ", signedIn \(s.signedIn), service \(s.service.rawValue)"
                           + ", stack \(s.stack.map(\.screen.eventName).joined(separator: " > "))")
    }
}
#endif
