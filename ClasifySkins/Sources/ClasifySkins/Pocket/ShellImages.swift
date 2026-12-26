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
    /// Draws and drops run here in their order, off the main thread.
    private let queue = DispatchQueue(label: "shell images", qos: .userInitiated)

    /// The metal of the shell that `state` shows, nil for the black one.
    public static func metal(in state: AppState) -> ShellMetal? { BuildParts.of(state.shownBuild).shell.metal }

    /// Does what `ShellKeep` said, for a phone screen of `size` points.
    public func run(_ step: ShellKeep.Step, size: CGSize, scale: CGFloat) {
        guard step != .init() else { return }
        queue.async { [self] in
            for metal in step.drop { _ = withSlot(metal) { $0 = nil; return nil } }
            for metal in step.draw { _ = picture(metal, size: size, scale: scale) }
        }
    }

    /// The shell for a phone screen of `size` points; nil on its side, where no device shows.
    func picture(_ metal: ShellMetal, size: CGSize, scale: CGFloat) -> CGImage? {
        guard size.width > 0, size.height > size.width, scale > 0 else { return nil }
        return withSlot(metal) { slot in
            if let slot, slot.size == size, slot.scale == scale { return slot }
            slot = Self.draw(metal, size: size, scale: scale).map { Picture(image: $0, size: size, scale: scale) }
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

    private static func draw(_ metal: ShellMetal, size: CGSize, scale: CGFloat) -> CGImage? {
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
        PlayLog.shared.add("shell drawn: \(metal.rawValue) \(width)x\(height) in \(Int((ContinuousClock.now - start) / .milliseconds(1))) ms")
        return image
    }
}
