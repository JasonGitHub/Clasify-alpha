import AppKit
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-196 (frame test, Jason OK 12:44 JST 12-04): the renderer draws the drop shadow in the
/// body's own frame (`K3DDropShadow`). At rest it must be `K3DShadow`'s, the 2D device's
/// SwiftUI shadow, or the shadow steps where the 2D device hands over. Both are drawn over a
/// light and a dark ground and compared below the device, beside it and at its corners.
@Suite @MainActor struct K3DDropShadowTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }
    /// Room round the device, in points.
    static let room: CGFloat = 120

    /// sRGB values at 2x, rows from the top.
    struct Picture {
        let width: Int
        let rgb: [SIMD3<Double>]

        /// The mean of 5 x 5 points about a point, 0 to 255.
        func mean(_ x: Int, _ y: Int) -> SIMD3<Double> {
            var sum = SIMD3<Double>.zero
            for dy in -2...2 { for dx in -2...2 { sum += rgb[((y + dy) * 2) * width + (x + dx) * 2] } }
            return sum / 25
        }
    }

    /// `K3DShadow` over `ground`, drawn by `ImageRenderer` at 2x.
    func swiftUI(black: Bool, ground: Double) throws -> Picture {
        let view = K3DShadow(angle: 0, lift: 0, black: black)
            .padding(Self.room)
            .background(Color(.sRGB, red: ground, green: ground, blue: ground))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        var rgb: [SIMD3<Double>] = []
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .clear
                rgb.append(SIMD3(c.redComponent, c.greenComponent, c.blueComponent) * 255)
            }
        }
        return Picture(width: bitmap.pixelsWide, rgb: rgb)
    }

    /// The renderer's frame with the shadow only (the body hidden), over `ground`.
    func metal(_ renderer: K3DRenderer, black: Bool, ground: Double) throws -> Picture {
        let size = CGSize(width: PocketSkin.size.width + 2 * Self.room, height: PocketSkin.size.height + 2 * Self.room)
        let bytes = try #require(renderer.image(K3DPose(black: black, shadow: true, hidden: true), screen: nil, size: size, scale: 2))
        let w = Int(size.width) * 2
        // Premultiplied BGRA over the ground.
        let rgb = stride(from: 0, to: bytes.count, by: 4).map { i in
            let a = Double(bytes[i + 3]) / 255
            return SIMD3(Double(bytes[i + 2]), Double(bytes[i + 1]), Double(bytes[i])) + ground * 255 * (1 - a)
        }
        return Picture(width: w, rgb: rgb)
    }

    @Test(.enabled(if: Self.hasMetal, "no Metal device"), arguments: [false, true])
    func theShadowIsTheSwiftUIShadowAtRest(_ black: Bool) throws {
        let renderer = try #require(K3DRenderer.shared)
        let r = Int(Self.room), w = Int(PocketSkin.size.width), h = Int(PocketSkin.size.height)
        // Below the device, beside it, at its lower corners, and far out.
        let points = [(w / 2, h + 5), (w / 2, h + 20), (w / 2, h + 40), (w / 2, h + 70), (-8, h / 2), (-25, h / 2), (w + 8, h / 2),
                      (w + 25, h / 2), (-10, h + 10), (w + 10, h + 10), (w / 2, h + 110)]
        var report: [String] = [], worst = 0.0
        for ground in [0.9, 0.1] {
            let swift = try swiftUI(black: black, ground: ground), drawn = try metal(renderer, black: black, ground: ground)
            for (x, y) in points {
                let a = swift.mean(x + r, y + r), b = drawn.mean(x + r, y + r)
                let d = max(abs(a.x - b.x), abs(a.y - b.y), abs(a.z - b.z))
                worst = max(worst, d)
                report.append("ground \(ground) at \(x),\(y): SwiftUI \(Int(a.y.rounded())) Metal \(Int(b.y.rounded()))")
            }
            // Inside the body's outline the shadow is cut away.
            let inside = drawn.mean(w / 2 + r, h / 2 + r)
            #expect(abs(inside.y - ground * 255) < 1, "inside the body: \(inside)")
        }
        print("K3DDropShadowTests \(black ? "black" : "silver") worst \(worst):\n" + report.joined(separator: "\n"))
        #expect(worst <= 3, "\(black ? "black" : "silver"): worst \(worst)\n" + report.joined(separator: "\n"))
    }
}
