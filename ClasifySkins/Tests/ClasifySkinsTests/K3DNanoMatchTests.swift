import AppKit
import ClasifyCore
import Foundation
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-196 (Jason 15:29 JST 12-03: "use the silver classic as reference for the silver nano"): the
/// 2D nano is the classic's drawing (card BL) on the nano's shape, and the 3D nano shows it as its
/// 2D layer, as the classic does. PNGs: Silver classic and Silver nano, 2D and 3D at 0, 0.5, 1,
/// 1.5, 2, 10 and 30 degrees, and every nano color at rest.
@Suite @MainActor struct K3DNanoMatchTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }
    static let angles = [0, 0.5, 1, 1.5, 2, 10, 30]
    /// Room round the body on the 3D canvas, so a turned body is not cut.
    static let margin = 60.0

    /// A state with the Body setting on the nano in a color, or as it is for nil (the classic).
    static func on(_ state: AppState, _ nano: K3DBody.NanoColor?) -> AppState {
        guard let nano else { return state }
        var s = state
        s.bodyOn = true; s.body = .nano; s.nanoColor = DeviceColor(rawValue: nano.rawValue.capitalized) ?? .silver
        return s
    }

    /// The 2D device at 2x, as `K3DSpike.snapshot` draws it: the classic, or the nano in a color.
    static func snapshot(_ nano: K3DBody.NanoColor?) -> CGImage? {
        let skin = PocketSkin(state: on(.silver, nano), interactive: false)
            .environment(\.pocketDropShadow, false).environment(\.animationTime, 0).environment(\.pocketSnapshot, true)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 2
        return renderer.cgImage
    }

    /// An image's BGRA bytes, premultiplied, at its own size.
    static func bgra(_ image: CGImage) -> [UInt8] {
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?
                .draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return bytes
    }

    /// The gray (mean of r, g, b) of a 2x picture at a point in points, over 2 x 2 px.
    static func gray(_ bytes: [UInt8], _ w: Int, _ x: Double, _ y: Double) -> Int {
        var sum = 0
        for dy in 0..<2 {
            for dx in 0..<2 {
                let i = ((Int(y * 2) + dy) * w + Int(x * 2) + dx) * 4
                sum += Int(bytes[i]) + Int(bytes[i + 1]) + Int(bytes[i + 2])
            }
        }
        return sum / 12
    }

    /// The tones the CTO measured (beta 550): top, side, above the bottom roll, the bottom roll,
    /// the left rim, the wheel's bottom ring. `x0`, `y0`: the body's top left on the picture.
    static func profile(_ bytes: [UInt8], _ w: Int, _ b: K3DBody, x0: Double, y0: Double) -> String {
        let wheel = K3DTry.wheel(b).box
        let spots: [(String, Double, Double)] = [
            ("top", b.width / 2, 6), ("side", 12, b.height * 0.55), ("low", b.width / 2, b.height - 8),
            ("roll", b.width / 2, b.height - 1.25), ("rim", 0.75, b.height * 0.55),
            ("ring", wheel.midX, wheel.maxY + 0.25),
        ]
        return spots.map { "\($0.0) \(gray(bytes, w, x0 + $0.1, y0 + $0.2))" }.joined(separator: ", ")
    }

    /// The 2D nano is the classic's drawing: the same tones at the same distances from the top,
    /// the sides and the bottom, within 3/255, and the 3D nano at 0° is its 2D picture.

    /// Every nano color at rest, 2D and 3D, for the PR.

    /// CLA-196 (Jason 16:32 JST 12-03: "consistent with classic"): with the nano chosen, the setup
    /// screens' small device is the nano in its color, as wide as the classic's small device and
    /// standing on the same floor, with the same glow and cable. PNGs: Hello, the color pick and
    /// log in, for the classic, the silver nano and the pink nano.

    func save(_ bytes: [UInt8], _ w: Int, _ h: Int, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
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
