import ClasifyCore
import UIKit

/// #1184 (Jason's BUILD OK 02:40 JST 12-23): which ways the app may turn. The build allows
/// Portrait and both Landscapes; this delegate narrows it to Portrait unless the album screen is
/// shipped (`PhoneScreen.innerScreenShown`), may show (`AppState.sidewaysAllowed`), and the
/// window's display is a phone's or the Duo's inner one (`SidewaysMask`). The Duo's outer display
/// never turns. The iPhone's own rotation lock still wins: iOS then never turns the app.
/// #1267 (Jason's BUILD OK 02:30 JST 12-24): on the Duo's inner display, with the album screen
/// allowed, only the wide ways (`PhoneTurns.wideOnly`), so the open Duo always shows it.
@MainActor final class PhoneOrientation: NSObject, UIApplicationDelegate {
    /// The app's store, set by `PhoneApp` once its model exists. Before that: Portrait.
    static weak var store: Store?
    /// The last answer, for the log line.
    private static var last: (PhoneTurns, PhoneMask)?

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        switch Self.mask(window?.windowScene) {
        case .portrait: return .portrait
        case .landscape: return .landscape
        case .allButUpsideDown: return .allButUpsideDown
        }
    }

    /// #1267: whether the display that shows `scene` is natively wider than high. iOS names the
    /// ways (portrait, landscape) by the native size. false with no display.
    static func nativeWide(_ scene: UIWindowScene?) -> Bool {
        guard let native = scene?.screen.nativeBounds.size else { return false }
        return native.width > native.height
    }

    /// The short side, in points, of the display that shows `scene`. The display's native size does
    /// not change when it turns, and it changes at once when a fold moves the scene to the other
    /// display (the store's `phoneScreen` comes a moment later). 0 with no display.
    static func displayShortSide(_ scene: UIWindowScene?) -> Double {
        guard let screen = scene?.screen else { return 0 }
        let native = screen.nativeBounds.size, scale = max(screen.nativeScale, 1)
        return Double(min(native.width, native.height) / scale)
    }

    static func turning(_ scene: UIWindowScene?) -> PhoneTurns {
        guard let store else { return .upright }
        // #1265: also wide only for the inner display's welcome and Access Is Off looks.
        return PhoneScreen.turning(sidewaysAllowed: store.state.sidewaysAllowed, holdsWide: store.state.innerHoldsWide,
                                   displayShortSide: displayShortSide(scene))
    }

    static func mask(_ scene: UIWindowScene?) -> PhoneMask {
        turning(scene).mask(nativeWide: nativeWide(scene))
    }

    /// Asks iOS again after the store's answer or the window's display changed, with one log line
    /// when the mask changes (fixed words and sizes only). #1267 (CTO): the line names the mask,
    /// the display's short side and whether it is natively wide, for the Simulator run.
    /// #1293: `instant` (a close left the window wide on the outer display) asks with no animation,
    /// so iOS turns the window upright at once behind the black cover (`PhoneFoldCover`).
    static func update(instant: Bool = false) {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            let turns = turning(scene), now = turns.mask(nativeWide: nativeWide(scene))
            guard last.map({ $0 != (turns, now) }) ?? true else { continue }
            last = (turns, now)
            PlayLog.shared.add("sideways: \(turns.word), mask \(now.rawValue) (display \(Int(displayShortSide(scene).rounded())) pt"
                               + (nativeWide(scene) ? ", natively wide)" : ")") + (instant ? ", turn with no animation" : ""))
            // The view controllers on screen ask iOS again (a view controller's call, iOS 16).
            let ask = {
                for window in scene.windows {
                    var controller = window.rootViewController
                    while let shown = controller {
                        shown.setNeedsUpdateOfSupportedInterfaceOrientations()
                        controller = shown.presentedViewController
                    }
                }
            }
            if instant { UIView.performWithoutAnimation(ask) } else { ask() }
            if turns == .wideOnly { askLock(scene, now) }
        }
    }

    /// #1267 way A (CTO GO 19:20 JST 12-24): on the Duo's inner display, a tall window can come
    /// although the mask is landscape only (Jason's log: "mask landscape (display 669 pt)", then a
    /// 669 x 951 window). The mask alone is a preference there (TN3192), so the app also asks the
    /// scene for the wide ways (`requestGeometryUpdate`, iOS 16). One log line says that the lock
    /// was asked, whether iOS holds the orientation now (`isInterfaceOrientationLocked`, iOS 26)
    /// and the window size; the "scene geometry" lines then show the window size that follows.
    /// Note: `prefersInterfaceOrientationLocked` (iOS 26) is read from the scene's root view
    /// controller, which SwiftUI's `WindowGroup` owns; this app cannot set it without its own root.
    static func askLock(_ scene: UIWindowScene, _ mask: PhoneMask) {
        let ways: UIInterfaceOrientationMask = switch mask {
        case .portrait: .portrait
        case .landscape: .landscape
        case .allButUpsideDown: .allButUpsideDown
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: ways)) { error in
            let code = (error as NSError).code
            Task { @MainActor in PlayLog.shared.add("inner lock: refused, code \(code)") }
        }
        let size = scene.coordinateSpace.bounds.size
        PlayLog.shared.add("inner lock: asked \(mask.rawValue), \(lockWord(scene)), window \(Int(size.width.rounded())) x \(Int(size.height.rounded())) pt")
    }

    /// "locked" or "not locked" (iOS 26 and later), "lock not known" before.
    static func lockWord(_ scene: UIWindowScene) -> String {
        if #available(iOS 26.0, *) {
            return scene.effectiveGeometry.isInterfaceOrientationLocked ? "locked" : "not locked"
        }
        return "lock not known"
    }
}
