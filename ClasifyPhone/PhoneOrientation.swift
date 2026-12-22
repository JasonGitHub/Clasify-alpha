import ClasifyCore
import UIKit

/// #1184 (Jason's BUILD OK 02:40 JST 12-23): which ways the app may turn. The build allows
/// Portrait and both Landscapes; this delegate narrows it to Portrait unless the album screen is
/// shipped (`PhoneScreen.innerScreenShown`), may show (`AppState.sidewaysAllowed`), and the
/// window's display is a phone's or the Duo's inner one (`SidewaysMask`). The Duo's outer display
/// never turns. The iPhone's own rotation lock still wins: iOS then never turns the app.
@MainActor final class PhoneOrientation: NSObject, UIApplicationDelegate {
    /// The app's store, set by `PhoneApp` once its model exists. Before that: Portrait.
    static weak var store: Store?
    /// The last answer, for the log line.
    private static var last: Bool?

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Self.allowed(window?.windowScene) ? .allButUpsideDown : .portrait
    }

    /// The short side, in points, of the display that shows `scene`. The display's native size does
    /// not change when it turns, and it changes at once when a fold moves the scene to the other
    /// display (the store's `phoneScreen` comes a moment later). 0 with no display.
    static func displayShortSide(_ scene: UIWindowScene?) -> Double {
        guard let screen = scene?.screen else { return 0 }
        let native = screen.nativeBounds.size, scale = max(screen.nativeScale, 1)
        return Double(min(native.width, native.height) / scale)
    }

    static func allowed(_ scene: UIWindowScene?) -> Bool {
        guard PhoneScreen.innerScreenShown, let store else { return false }
        return SidewaysMask.allows(store.state.sidewaysAllowed, displayShortSide: displayShortSide(scene))
    }

    /// Asks iOS again after the store's answer or the window's display changed, with one log line
    /// when the answer changes (fixed words only).
    static func update() {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            let now = allowed(scene)
            guard now != last else { continue }
            last = now
            PlayLog.shared.add("sideways: \(now ? "allowed" : "not allowed")")
            // The view controllers on screen ask iOS again (a view controller's call, iOS 16).
            for window in scene.windows {
                var controller = window.rootViewController
                while let shown = controller {
                    shown.setNeedsUpdateOfSupportedInterfaceOrientations()
                    controller = shown.presentedViewController
                }
            }
        }
    }
}
