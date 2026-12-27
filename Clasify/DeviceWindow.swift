import AppKit
import ClasifyAppleMusic
import ClasifyCore
import ClasifyShell
import ClasifySkins
import QuartzCore
import os
import SwiftUI

@MainActor
enum DeviceWindow {
    static let id = "device"
    /// Clear room around the device for its shadow: radius 20, 20 down (CLA-92). A smaller
    /// margin cuts the shadow off at the window's edge. The shadow falls down, so the top needs
    /// little room; a small top lets the device reach the menu bar when dragged (CLA-94).
    static let margin = EdgeInsets(top: 5, leading: 60, bottom: 90, trailing: 60)
    /// Opens a new device window. AppContent sets it, because only a view gets `openWindow`.
    static var open: (() -> Void)?

    /// The How to Use window (CLA-77) and the Report a Problem window (CLA-166) are not the device.
    private static func isHelp(_ window: NSWindow) -> Bool {
        window.title == HowToUse.title || window.identifier?.rawValue.hasPrefix(HowToUseWindow.id) == true
            || window.title == ReportProblem.title
    }

    /// Card AN.1: the device window. `WindowShadowOff`'s hook sets it, because only the device
    /// window has that hook. Weak: a closed window goes away.
    static weak var device: NSWindow?
    /// The fade in and out (345). CLA-163, card CE H.2 (a): with `hints.trial` on, a soft
    /// 0.45 s fade in place that also scales the device 98 to 100 %.
    private static var fade: Double { HintsTrial.on ? 0.45 : 0.15 }
    /// The window that is fading out now. A show during the fade cancels the hide.
    private static var hiding: NSWindow?
    /// The window that `show()` is fading in now. The unhide does not jump it to alpha 1.
    private static var showing: NSWindow?

    /// The device window, or with no hook report, the first normal window that is not a panel,
    /// the menu bar or How to Use.
    private static var deviceWindow: NSWindow? {
        device ?? NSApp.windows.first {
            !($0 is NSPanel) && $0.level == .normal && ($0.isVisible || $0.isMiniaturized) && !isHelp($0)
        }
    }

    /// Build 323: true from the icon's hide until a show or an unhide by any other way. Then
    /// a click always shows, whatever AppKit reports about the hidden window.
    static private(set) var iconHid = false

    /// The menu bar icon hid myPod, the same way as Cmd+H.
    static var isHidden: Bool { NSApp.isHidden || iconHid }

    /// The person can see myPod now: the app is not hidden, and the device window is on this
    /// Space, not in the Dock, and not fully covered by other windows. Whether myPod is the
    /// active app does not count: a status item click does not activate it.
    static var isShown: Bool {
        guard !NSApp.isHidden, hiding == nil, let window = deviceWindow else { return false }
        return window.isVisible && !window.isMiniaturized && window.isOnActiveSpace && isSeen(window)
    }

    /// CLA-119: the 3D room the skin adds round the margin now (Codex on #360).
    static var room = EdgeInsets()

    /// CLA-162: where the device is now, for `day_active`, or nil when the person cannot see it:
    /// hidden, in the Dock, on another Space, faded out or fully covered. A partly covered
    /// device counts as seen here. The area is that of the device's center (not the clear
    /// margin), on the screen that holds the center, so a window across 2 screens counts once.
    /// Only myPod's own window: nothing about other apps or the screen's content.
    static var spot: WindowSpot? {
        guard !NSApp.isHidden, hiding == nil, let window = deviceWindow, window.isVisible, !window.isMiniaturized,
              window.isOnActiveSpace, window.alphaValue > 0, window.occlusionState.contains(.visible) else { return nil }
        let f = window.frame, m = margin + room
        let center = CGPoint(x: f.minX + m.leading + (f.width - m.leading - m.trailing) / 2,
                             y: f.minY + m.bottom + (f.height - m.top - m.bottom) / 2)
        let screens = NSScreen.screens
        guard let screen = screens.first(where: { $0.frame.contains(center) }) ?? window.screen else { return nil }
        let s = screen.frame
        // The main screen (with the menu bar) is the one at origin zero. Not by NSScreen object
        // identity: AppKit can give new objects after a screen change. A zero-size or non-finite
        // screen (during a display change) gives nil: that report counts nothing.
        return WindowSpot.at(x: center.x, y: center.y, screenMinX: s.minX, screenMaxY: s.maxY, width: s.width, height: s.height,
                             mainScreen: s.origin == .zero, screens: screens.count,
                             display: (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue ?? 0)
    }

    /// The one rule for a partly covered myPod (Jason, 13:10 JST 11-19): it counts as shown
    /// only when no other window covers any part of the device, so the first click brings a
    /// partly covered myPod to the front. A window over only the clear margin does not count.
    /// The window list gives bounds and layers with no Screen Recording permission.
    private static func isSeen(_ window: NSWindow) -> Bool {
        window.occlusionState.contains(.visible) && !isCovered(window)
    }

    /// Another app's window covers some part of the device.
    private static func isCovered(_ window: NSWindow) -> Bool {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenAboveWindow, .excludeDesktopElements],
                                                    CGWindowID(window.windowNumber)) as? [[String: Any]] else { return false }
        let ownPID = Int(ProcessInfo.processInfo.processIdentifier)
        let above = list.compactMap { info -> WindowCover.Window? in
            // myPod's own windows (How to Use, the menu bar icon) never cover the device.
            guard info[kCGWindowOwnerPID as String] as? Int != ownPID,
                  let dict = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: dict as CFDictionary) else { return nil }
            return WindowCover.Window(bounds: box(rect), layer: info[kCGWindowLayer as String] as? Int ?? 0,
                                      alpha: info[kCGWindowAlpha as String] as? Double ?? 1)
        }
        let mainHeight = Double(NSScreen.screens.first?.frame.height ?? 0)
        let device = WindowCover.device(frame: box(window.frame), mainHeight: mainHeight,
                                        top: Double(margin.top), leading: Double(margin.leading),
                                        bottom: Double(margin.bottom), trailing: Double(margin.trailing))
        return WindowCover.isCovered(device, by: above)
    }

    private static func box(_ r: CGRect) -> WindowCover.Box {
        WindowCover.Box(x: Double(r.minX), y: Double(r.minY), width: Double(r.width), height: Double(r.height))
    }

    /// ⌘W (`CloseCommands`): another key window closes as usual. The device window, or no key
    /// window while the device shows, goes to the reducer, which answers `.hideWindow` after the
    /// first setup.
    static func close(store: Store?) {
        if let key = NSApp.keyWindow, key !== deviceWindow {
            key.performClose(nil)
            return
        }
        store?.send(.closeWindow)
    }

    /// Card AN.1, 344-345: fades the device window out, then hides the app as Cmd+H does. The
    /// system keeps every window and gives the front to the app under myPod. The music goes on.
    static func hide() {
        guard !NSApp.isHidden, let window = deviceWindow, window.isVisible else { return }
        hiding = window
        NSAnimationContext.runAnimationGroup { context in
            context.duration = fade
            if HintsTrial.on { context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut) }
            window.animator().alphaValue = 0
        }
        if HintsTrial.on { scale(window, from: 1, to: 0.98) }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(fade))
            guard hiding === window else { return }  // a click showed it again during the fade
            hiding = nil
            // Build 321 (Jason, Finder active): alpha 1 here drew one frame before the hide took
            // effect. The window stays at alpha 0; `show()` or `unhidden()` brings it back.
            iconHid = true
            NSApp.hide(nil)
            window.contentView?.layer?.transform = CATransform3DIdentity  // CLA-163: hidden at alpha 0, so no jump shows
            // The hide did not happen: do not leave an invisible window.
            try? await Task.sleep(for: .seconds(0.5))
            // `iconHid` stays: AppKit may report not hidden after a hide that did happen.
            if !NSApp.isHidden, hiding == nil, showing == nil, window.alphaValue == 0 { window.alphaValue = 1 }
        }
    }

    /// CLA-163, card CE H.2 (a): scales the device window's content about its center, in step
    /// with the fade. It ends at `to`; a scale of 1 leaves no transform behind.
    private static func scale(_ window: NSWindow, from: CGFloat, to: CGFloat) {
        guard let view = window.contentView else { return }
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let mid = CGPoint(x: layer.bounds.midX, y: layer.bounds.midY)
        func transform(_ s: CGFloat) -> CATransform3D {
            CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(mid.x, mid.y, 0), s, s, 1), -mid.x, -mid.y, 0)
        }
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = transform(from)
        animation.toValue = transform(to)
        animation.duration = fade
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.transform = to == 1 ? CATransform3DIdentity : transform(to)
        layer.add(animation, forKey: "hintsTrialScale")
    }

    /// The app came back by any way: a device window that the icon faded out shows at full
    /// strength. Not while `show()` fades it in: that fade ends at alpha 1 itself.
    static func unhidden() {
        if showing == nil { iconHid = false }
        guard let window = deviceWindow, showing !== window, hiding == nil else { return }
        window.alphaValue = 1
    }

    /// Card AN.1, 344-345: unhides myPod and fades the device window in where it was. A
    /// window that is already in front stays as it is, so a show at launch changes nothing.
    /// A window behind other apps, in the Dock or on another Space (356) comes here.
    static func show() {
        let fading = hiding
        hiding = nil  // cancels a hide that is still fading
        let wasHidden = NSApp.isHidden || iconHid
        iconHid = false
        if wasHidden {
            deviceWindow?.alphaValue = 0
            showing = deviceWindow
            // Build 321 (Chrome active): `unhide(_:)` also activates myPod. macOS refuses that
            // from a status item click, and the windows stayed off the screen for one click.
            NSApp.unhideWithoutActivation()
            if deviceWindow?.isMiniaturized == true { deviceWindow?.deminiaturize(nil) }  // back from the Dock too
            deviceWindow?.orderFrontRegardless()  // in front even if macOS does not activate myPod
            NSApp.activate()
        } else if fading == nil && isShown {
            return
        } else if !raise() {
            open?()  // the device window was closed: open a new one
            return
        }
        // A device window is there, so always fade it in, also if `unhide` has not put it on
        // the screen yet. Only with no device window at all, open one.
        guard let window = deviceWindow else { showing = nil; open?(); return }
        showing = window
        NSAnimationContext.runAnimationGroup { context in
            context.duration = fade
            if HintsTrial.on { context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut) }
            window.animator().alphaValue = 1
        }
        if HintsTrial.on { scale(window, from: 0.98, to: 1) }
        // The fade's end: the window is fully on, even when the animation did not run.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(fade))
            if showing === window { showing = nil }
            guard hiding !== window else { return }  // a click hid it again during the fade
            window.alphaValue = 1
            // The unhide may end late, and AppKit's window state may not tell. After every show
            // from hidden, do what the person's second click did in build 321 (the calls of
            // `raise()`): unhide again if needed, then put the device window in front.
            if wasHidden {
                if NSApp.isHidden { NSApp.unhideWithoutActivation() }
                if window.isMiniaturized { window.deminiaturize(nil) }
                window.makeKeyAndOrderFront(nil)
                window.orderFrontRegardless()
                // Last step: no device window at all. `open` is a WindowGroup `openWindow`, which
                // always makes a new window, so never while the device window still exists.
                if !window.isVisible && device == nil { open?() }
            }
        }
    }

    /// Puts the device window in front and makes Clasify active: back from the Dock when it
    /// is minimized. Returns false when there is no such window, for example after a close.
    @discardableResult static func raise() -> Bool {
        // Not a panel, the menu bar or a menu. The plain window may not say that it can be
        // key, so a window that can is only preferred.
        let windows = NSApp.windows.filter {
            !($0 is NSPanel) && $0.level == .normal && ($0.isVisible || $0.isMiniaturized) && !isHelp($0)
        }
        let shown = device.flatMap { $0.isVisible || $0.isMiniaturized ? $0 : nil }  // card AN.1: the device first
        guard let window = shown ?? windows.first(where: { $0.canBecomeKey }) ?? windows.first else { return false }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        // A menu bar icon click does not make myPod active, and macOS may refuse the request
        // below. Without this, the window stays behind the other app's windows.
        window.orderFrontRegardless()
        NSApp.activate()
        return true
    }
}

/// CLA-122: the device window's root. `K3DRoomAnchor` places the content (with the margin)
/// by the room's split, so the device stays put when the window and the content change size in
/// different frames. Each window has its own split.
struct DeviceRoot<Content: View>: View {
    let content: Content
    @State private var split = K3DRoomAnchor.Fraction()

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        K3DRoomAnchor(fraction: split) {
            content.padding(DeviceWindow.margin)
        }
        .environment(\.roomSplit, split)
    }
}
