import ClasifyCore
import CoreGraphics
import Foundation
import Synchronization

/// CLA-408: the metal shells' pictures, at most one of each, in memory only (15 MB on a Pro Max).
/// `ShellKeep` says which stay. A picture that is not there when the skin asks is drawn at once,
/// so a wrong or empty shell never shows.
public final class ShellImages: Sendable {
    public static let shared = ShellImages()

    private struct Picture: @unchecked Sendable {  // safe: a CGImage never changes after it is made
        let image: CGImage
        let size: CGSize, scale: CGFloat
    }
    /// One lock for each metal: who asks for a shell that is being drawn waits for that one only.
    private let graphite = Mutex<Picture?>(nil), silver = Mutex<Picture?>(nil)
    /// The size and scale that `PhoneShell` last had, black too: a picture drawn ahead has the
    /// exact size that the skin asks for later, so the skin never draws it again.
    private let place = Mutex<Place?>(nil)
    struct Place: Equatable, Sendable { var size: CGSize, scale: CGFloat }
    /// Draws and drops run here in their order, off the main thread.
    private let queue = DispatchQueue(label: "shell images", qos: .userInitiated)

    /// The metal of the shell that `state` shows, nil for the black one.
    public static func metal(in state: AppState) -> ShellMetal? { BuildParts.of(state.shownBuild, custom: state.custom).shell.metal }

    func note(_ place: Place) { self.place.withLock { $0 = place } }
    var noted: Place? { place.withLock { $0 } }

    /// Does what `ShellKeep` said, at `PhoneShell`'s size.
    public func run(_ step: ShellKeep.Step) {
        guard step != .init() else { return }
        queue.async { [self] in
            for metal in step.drop { _ = withSlot(metal) { $0 = nil; return nil } }
            guard let place = noted else { return }  // no device on screen yet: the skin draws it
            for metal in step.draw { _ = picture(metal, size: place.size, scale: place.scale, ahead: true) }
        }
    }

    /// The shell for a phone screen of `size` points; nil on its side, where no device shows.
    /// `ahead`: not for the skin, for the log line only.
    func picture(_ metal: ShellMetal, size: CGSize, scale: CGFloat, ahead: Bool = false) -> CGImage? {
        guard size.width > 0, size.height > size.width, scale > 0 else { return nil }
        return withSlot(metal) { slot in
            if let slot, slot.size == size, slot.scale == scale { return slot }
            slot = Self.draw(metal, size: size, scale: scale, ahead: ahead).map { Picture(image: $0, size: size, scale: scale) }
            return slot
        }?.image
    }

    /// For tests: is it in memory?
    func has(_ metal: ShellMetal) -> Bool { withSlot(metal) { $0 } != nil }
    /// For tests: waits for the draws and drops asked so far.
    func settle() { queue.sync {} }

    private func withSlot(_ metal: ShellMetal, _ body: (inout Picture?) -> Picture?) -> Picture? {
        switch metal {
        case .graphite: graphite.withLock { body(&$0) }
        case .silver: silver.withLock { body(&$0) }
        }
    }

    private static func draw(_ metal: ShellMetal, size: CGSize, scale: CGFloat, ahead: Bool) -> CGImage? {
        let start = ContinuousClock.now
        let width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
        let light = ShellLight(metal, width: width, height: height, scale: scale,
                               corners: .of(width: size.width, height: size.height, scale: scale))
        // sRGB, 4 bytes a pixel: the small grey format has another curve, and Graphite's dark
        // edge would come out wrong.
        guard let provider = CGDataProvider(data: light.pixels() as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                            space: space, bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        PlayLog.shared.add("shell drawn: \(metal.rawValue) \(width)x\(height) in \(Int((ContinuousClock.now - start) / .milliseconds(1))) ms, \(ahead ? "ahead" : "by the skin")")
        return image
    }
}
