import SwiftUI
#if os(macOS)
import AppKit

/// CLA-202: the image and font types of the platform. On the Mac they are AppKit's, so the Mac
/// code makes the same calls as before.
typealias PlatformImage = NSImage
typealias PlatformFont = NSFont

extension Image {
    init(platformImage: PlatformImage) { self.init(nsImage: platformImage) }
}

extension PlatformImage {
    /// A bundled PNG.
    static func png(at url: URL) -> PlatformImage? { NSImage(contentsOf: url) }
}
#else
import UIKit

typealias PlatformImage = UIImage
typealias PlatformFont = UIFont

extension Image {
    init(platformImage: PlatformImage) { self.init(uiImage: platformImage) }
}

extension PlatformImage {
    /// A bundled PNG.
    static func png(at url: URL) -> PlatformImage? { UIImage(contentsOfFile: url.path) }
}
#endif

extension View {
    /// The device's keys, taken at the window level (`KeyCatcher`). CLA-202: Mac only; on iOS
    /// it does nothing.
    func catchesKeys(_ on: Bool, _ onKey: @escaping @MainActor (KeyEquivalent, _ repeated: Bool) -> Bool) -> some View {
        #if os(macOS)
        return background { if on { KeyCatcher(onKey: onKey) } }
        #else
        return self
        #endif
    }

    /// Trackpad and mouse-wheel scrolling as wheel detents (`ScrollCatcher`). CLA-202: Mac only;
    /// on iOS it does nothing.
    /// Each detent comes with whether a trackpad made it.
    func catchesScroll(_ on: Bool, _ onDetent: @escaping @MainActor (Int, Bool) -> Void) -> some View {
        #if os(macOS)
        return background { if on { ScrollCatcher(onDetent: onDetent) } }
        #else
        return self
        #endif
    }

    /// CLA-239: a finger's touch-down and lift in this view's circle, straight from UIKit
    /// (`TouchCatcher`), with the down point in the view's own points. iOS only; on the Mac it
    /// does nothing.
    func catchesTouches(_ on: Bool, down: @escaping @MainActor (CGPoint) -> Void, up: @escaping @MainActor () -> Void) -> some View {
        #if os(iOS)
        return background { if on { TouchCatcher(down: down, up: up) } }
        #else
        return self
        #endif
    }
}
