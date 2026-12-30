import AppKit
import ClasifyAppleMusic
import ClasifyCore
import ClasifyShell
import ClasifySkins
import QuartzCore
import os
import SwiftUI

/// A Dock click brings the device window to the front, also when Clasify is active and the
/// window is behind another app's window (CLA-47). With no window, SwiftUI opens one.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// CLA-185: the menu bar icon and the window watcher wait for this (`AppLaunch`).
    func applicationDidFinishLaunching(_ notification: Notification) { AppLaunch.finished() }

    /// Paid flow: `mypod://` links come here, not to SwiftUI, so no second device window opens.
    /// Set before the launch ends, so a link that started myPod is not lost.
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(openLink(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    /// Gets each link's key; `AppModel` sets it. A link before that waits in `heldKeys`.
    static var openKey: ((String) -> Void)? {
        didSet { if let openKey { heldKeys.forEach(openKey); heldKeys = [] } }
    }
    private static var heldKeys: [String] = []

    /// Only the one link form, `mypod://open?k=KEY`, does anything (`OpenLink`). The key is
    /// never logged or stored.
    @objc func openLink(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let text = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
              let url = URL(string: text), let key = OpenLink.key(from: url) else { return }
        if let open = Self.openKey { open(key) } else { Self.heldKeys = Array((Self.heldKeys + [key]).suffix(1)) }
    }

    /// Card AN.1, 345: the icon's hide leaves the device window at alpha 0 (no blink). Every
    /// other way back (Dock, Cmd+Tab, Settings row Off) shows it at full strength here.
    func applicationDidUnhide(_ notification: Notification) { DeviceWindow.unhidden() }

    /// CLA-182: runs at a normal quit. It sends `.willQuit` and answers true when events wait
    /// to go out; it then calls `done` once they went out, or after at most about 2 s.
    static var quit: ((_ done: @escaping @MainActor () -> Void) -> Bool)?

    private static var replied = false

    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        Self.replied = false
        guard let quit = Self.quit, quit({ Self.reply() }) else { return .terminateNow }
        // The queue is .main, so this runs on the main actor. Never wait longer than this.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { MainActor.assumeIsolated { Self.reply() } }
        return .terminateLater
    }

    /// The answer to `.terminateLater`, once.
    private static func reply() {
        guard !replied else { return }
        replied = true
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Card AN.1, 347: the Dock icon also shows a myPod that the menu bar icon hid.
        if DeviceWindow.isHidden { DeviceWindow.show(); return false }
        if DeviceWindow.raise() { return false }
        // Only How to Use shows. SwiftUI opens a window by itself only when none shows.
        if flag, let open = DeviceWindow.open {
            open()
            return false
        }
        return true
    }
}
