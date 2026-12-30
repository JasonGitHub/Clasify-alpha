import AppKit
import ClasifyCore
import Foundation
import Metal
import Testing

@testable import ClasifySkins

/// CLA-119: the 3D front has the mock's 2D layer (k3d_src3.js `t2`): the 2D device's picture plus
/// only the change of the 3D light from rest. So at 0° the 3D front is the 2D device.
@Suite @MainActor struct K3DFlatLayerTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    /// At 0°, at 2x, every pixel 3 pt or more inside the device's outline is the 2D picture's
    /// pixel within 1/255, in both colors. Within 3 pt of the edge the plate's round takes the 3D
    /// light only, as in the mock. PNGs: the 2D picture, the 3D frame, and their difference x16.

    /// The 2D layer shows only in the picture's own color: in the first half of a color spin the
    /// 3D body is the old color, and the front is 3D only there (as before CLA-119).

    /// The picture is the face as it is at the swap: the wheel key under the pointer is drawn so.

    /// CLA-119: a color spin's picture shows the centre button let go (the press that started
    /// the spin lets go a moment later), and keeps the key under the pointer.

    func save(_ bytes: [UInt8], _ w: Int, _ h: Int, _ name: String, alpha: Bool) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        var copy = bytes
        let info = (alpha ? CGImageAlphaInfo.premultipliedFirst : .noneSkipFirst).rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let image = copy.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)?.makeImage()
        }
        guard let image, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("pocket-\(name).png"))
    }
}
