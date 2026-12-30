import AppKit
import ClasifyCore
import Foundation
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-119, #263 design check: a black line on the 3D body's right and bottom edge from 1°.
/// The cause: `K3DShadow`'s hidden black copy (the section hull) is wider than the mesh's real
/// outline, and its mask keeps a band 1.5 pt outside the outline. Now only its shadow draws.
@Suite @MainActor struct K3DRimTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    /// The cause, in numbers: how far the section hull runs past the mesh's outline.

    /// At 1, 2, 3 and 5°, the 3D body with its shadow on a clear background: where the body has
    /// no pixel, nothing is opaque (only the soft shadow), and on Silver the last opaque rim
    /// pixel at mid height on the right and in the middle of the bottom is not dark (90 or more).

    /// Straight RGBA bytes of an image, in sRGB.
    static func rgba(_ image: CGImage, _ w: Int, _ h: Int) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        for i in stride(from: 0, to: bytes.count, by: 4) where bytes[i + 3] > 0 && bytes[i + 3] < 255 {
            let a = Double(bytes[i + 3])
            for c in 0..<3 { bytes[i + c] = UInt8(min(255, (Double(bytes[i + c]) * 255 / a).rounded())) }
        }
        return bytes
    }

    /// Rec. 601 luminance of the RGB at `i`.
    static func luminance(_ bytes: [UInt8], _ i: Int) -> Int {
        let r = Double(bytes[i]), g = Double(bytes[i + 1]), b = Double(bytes[i + 2])
        return Int((0.299 * r + 0.587 * g + 0.114 * b).rounded())
    }
}
