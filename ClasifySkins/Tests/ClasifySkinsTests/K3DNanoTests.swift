import AppKit
import Foundation
import Metal
import Testing

@testable import ClasifySkins

/// CLA-196: the nano (N.3D.1) is a second body of the same 3D engine. Only these tests draw it.
@Suite @MainActor struct K3DNanoTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    /// The classic's shader is the source as it was, byte for byte; each number piece is in it.

    /// Closed only: no Take apart parts. The body is 388 x 518 x 48.

    /// The textures are bundled at 776 x 1036 px, and every LCD pixel is in the body's LCD rect.

    /// MATCH (READMEs of n3d1-frozen and n3d2-frozen): the reference poses (turn, tilt) on the reference
    /// canvas, 560 x 640 pt at 1 px per pt, with the mock's camera (1 pt per pt at the body's center).
    /// The PNGs are Silver at the 6 poses, and every other color at [0, 0] and [30, 15].

    func save(_ bytes: [UInt8], _ size: CGSize, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let w = Int(size.width), h = Int(size.height)
        var copy = bytes
        let image = copy.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage()
        }
        guard let image, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("pocket-\(name).png"))
    }
}
