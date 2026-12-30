import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Card BL's 2D look, the device's look in every build (CLA-101). The
/// expected colors come from `design-review/round17/bl/v3/k8.json`, BL v3 (Silver as in v2). Points are in device
/// points, read at 2x.
@Suite @MainActor struct BLTests {
    struct Shot {
        let bitmap: NSBitmapImageRep

        /// A pixel of the 2x bitmap.
        func pixel(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
            let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .clear
            return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
        }

        /// The mean of 9 x 9 points around a point, so the grain averages out.
        func mean(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
            var sum = (r: 0, g: 0, b: 0)
            for dy in -4...4 {
                for dx in -4...4 {
                    let c = pixel((x + dx) * 2, (y + dy) * 2)
                    sum.r += c.r; sum.g += c.g; sum.b += c.b
                }
            }
            return (sum.r / 81, sum.g / 81, sum.b / 81)
        }
    }

    func render(_ color: DeviceColor, _ name: String) throws -> Shot {
        var state = AppState.silver
        state.deviceColor = color
        let renderer = ImageRenderer(content: PocketSkin(state: state, interactive: false))
        renderer.scale = 2
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("pocket-\(name).png"))
        }
        return Shot(bitmap: bitmap)
    }

    /// One flat color drawn and read back the same way.
    func reference(_ hex: UInt32) throws -> (r: Int, g: Int, b: Int) {
        let renderer = ImageRenderer(content: Color(hex: hex).frame(width: 10, height: 10))
        renderer.scale = 2
        return Shot(bitmap: NSBitmapImageRep(cgImage: try #require(renderer.cgImage))).pixel(10, 10)
    }

    func near(_ a: (r: Int, g: Int, b: Int), _ b: (r: Int, g: Int, b: Int)) -> Bool {
        abs(a.r - b.r) < 12 && abs(a.g - b.g) < 12 && abs(a.b - b.b) < 12
    }

    static let x = 183, wheelTop = 321, centerY = 433

    /// Silver: the light tone with its side shade, the light wheel with its thin ring, and the
    /// flat light center.

    /// Black (v3): the charcoal tone, the #202123 wheel and the shaded center.
}
