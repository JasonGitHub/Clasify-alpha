import AppKit
import ClasifyCore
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

    /// A picture at 2x, read as sRGB where asked (reading every pixel takes minutes).
    struct Picture {
        let bitmap: NSBitmapImageRep

        /// The mean of 5 x 5 points about a point, 0 to 255.
        func mean(_ x: Int, _ y: Int) -> SIMD3<Double> {
            var sum = SIMD3<Double>.zero
            for dy in -2...2 {
                for dx in -2...2 {
                    let c = bitmap.colorAt(x: (x + dx) * 2, y: (y + dy) * 2)?.usingColorSpace(.sRGB) ?? .clear
                    sum += SIMD3(c.redComponent, c.greenComponent, c.blueComponent) * 255
                }
            }
            return sum / 25
        }
    }

    /// The view over `ground`, drawn by `ImageRenderer` at 2x and read as sRGB. Both shadows are
    /// read this way, so the ground reads the same in both.
    func picture<V: View>(_ view: V, ground: Double) throws -> Picture {
        let renderer = ImageRenderer(content: view.background(Color(.sRGB, red: ground, green: ground, blue: ground)))
        renderer.scale = 2
        return Picture(bitmap: NSBitmapImageRep(cgImage: try #require(renderer.cgImage)))
    }

    /// The renderer's frame with the shadow only (the body hidden), as a SwiftUI image: premultiplied
    /// BGRA, rows from the top, in sRGB (the Metal view's color space).
    func metal(_ renderer: K3DRenderer, black: Bool) throws -> some View {
        let size = CGSize(width: PocketSkin.size.width + 2 * Self.room, height: PocketSkin.size.height + 2 * Self.room)
        var bytes = try #require(renderer.image(K3DPose(black: black, shadow: true, hidden: true), screen: nil, size: size, scale: 2))
        let w = Int(size.width) * 2, h = Int(size.height) * 2
        let image = try #require(bytes.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage()
        })
        return Image(decorative: image, scale: 2).frame(width: size.width, height: size.height)
    }


    /// CLA-299 step 2: the rest cases for the edge test and Designer 2's pictures: the classic in
    /// Silver and Black, the nano in Silver (its first color), Pink and Black.
    static let restCases: [(name: String, nano: K3DBody.NanoColor?, black: Bool)] = [
        ("classic-silver", nil, false), ("classic-black", nil, true),
        ("nano-silver", .silver, false), ("nano-pink", .pink, false), ("nano-black", .black, true),
    ]

    /// CLA-299 step 2 (#875 rest pictures from the frame test: at the bottom corners the 2D
    /// device's edge showed the ground, with no dark line): at rest the 2D device, its own shadow
    /// off, over the renderer's frame (body hidden) is the 2D device with its own shadow, also in
    /// the edge pixels round the corners, where the 2D outline is not the mesh's. The pictures go
    /// to `SNAPSHOT_DIR` at 1x and 2x as `rest-shadow-<case>-<swiftui|metal>-<scale>.png`.
}
