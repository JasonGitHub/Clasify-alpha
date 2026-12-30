import AppKit
import Foundation
import Testing

@testable import ClasifySkins

/// CLA-105 B3: the take-apart parts' printed textures, drawn in code as the mock's canvases.
/// PNGs for the design check: `pocket-k3d-print-label.png`, `-board.png`, `-parts.png`.
@Suite struct K3DPrintsTests {
    /// Pixels where `test` holds, counted on every 4th pixel of every 4th row.
    func count(_ bytes: [UInt8], _ w: Int, _ h: Int, _ test: (UInt8, UInt8, UInt8) -> Bool) -> Int {
        var n = 0
        for y in stride(from: 0, to: h, by: 4) {
            for x in stride(from: 0, to: w, by: 4) {
                let i = (y * w + x) * 4
                if test(bytes[i], bytes[i + 1], bytes[i + 2]) { n += 1 }
            }
        }
        return n
    }

    func save(_ bytes: [UInt8], _ w: Int, _ h: Int, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        var copy = bytes
        let image = copy.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)?.makeImage()
        }
        guard let image, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("pocket-k3d-print-\(name).png"))
    }

    /// The labels: opaque, the drive label pale with dark text, and the ribbon rows' white
    /// print on black (the shader reads its red).

    /// The board: white text (red channel) on black, and blue keep-out boxes under it, wheel
    /// side left and chip side right.

    /// The other parts: white text, and the shield's stamp in red only (no blue pen tick: Jason
    /// 15:13 JST 11-14). Green only for the K.3D.11 jack can's stamp and chip print, in their box.

    /// The time to draw all three, for the log (they are drawn off the main actor).
}
