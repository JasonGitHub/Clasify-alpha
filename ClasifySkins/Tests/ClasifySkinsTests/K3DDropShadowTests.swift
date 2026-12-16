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

    @Test(.enabled(if: Self.hasMetal, "no Metal device"), arguments: [false, true])
    func theShadowIsTheSwiftUIShadowAtRest(_ black: Bool) throws {
        let renderer = try #require(K3DRenderer.shared)
        let r = Int(Self.room), w = Int(PocketSkin.size.width), h = Int(PocketSkin.size.height)
        // Below the device, beside it, at its lower corners, and far out.
        let points = [(w / 2, h + 5), (w / 2, h + 20), (w / 2, h + 40), (w / 2, h + 70), (-8, h / 2), (-25, h / 2), (w + 8, h / 2),
                      (w + 25, h / 2), (-10, h + 10), (w + 10, h + 10), (w / 2, h + 110)]
        var report: [String] = [], worst = 0.0
        for ground in [0.9, 0.1] {
            let swift = try picture(K3DShadow(angle: 0, lift: 0, black: black).padding(Self.room), ground: ground)
            let drawn = try picture(try metal(renderer, black: black), ground: ground)
            for (x, y) in points {
                let a = swift.mean(x + r, y + r), b = drawn.mean(x + r, y + r)
                let d = max(abs(a.x - b.x), abs(a.y - b.y), abs(a.z - b.z))
                worst = max(worst, d)
                report.append("ground \(ground) at \(x),\(y): SwiftUI \(Int(a.y.rounded())) Metal \(Int(b.y.rounded()))")
            }
            // CLA-299 step 2: with the body hidden (at rest, under the opaque 2D device) the
            // shadow is not cut away: it runs on under the body, as SwiftUI's does.
            let inside = drawn.mean(w / 2 + r, h / 2 + r), out = drawn.mean(w / 2 + r, h + 115 + r)
            #expect(abs(inside.y - out.y) > 1, "inside the body: \(inside), the ground: \(out)")
        }
        let name = black ? "black" : "silver", text = report.joined(separator: "\n")
        print("K3DDropShadowTests \(name) worst \(worst):\n\(text)")
        #expect(worst <= 3, "\(name): worst \(worst)\n\(text)")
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
    @Test(.enabled(if: Self.hasMetal, "no Metal device"), arguments: 0..<5)
    func theRestEdgeIsTheSwiftUIOne(_ index: Int) throws {
        let (name, nano, black) = Self.restCases[index]
        let body = nano.map { K3DBody.nano($0) } ?? .classic
        let renderer = try #require(nano == nil ? K3DRenderer.shared : K3DRenderer(body: body))
        var state = AppState.silver
        state.deviceColor = black ? .black : .silver
        state = K3DNanoMatchTests.on(state, nano)
        let r = Int(Self.room), w = Int(body.size.width), h = Int(body.size.height)
        let device = PocketSkin(state: state, interactive: false).environment(\.animationTime, 0)
        let size = CGSize(width: body.size.width + 2 * Self.room, height: body.size.height + 2 * Self.room)
        var bytes = try #require(renderer.image(K3DPose(black: black, shadow: true, hidden: true), screen: nil, size: size, scale: 2))
        let frame = try #require(bytes.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: Int(size.width) * 2, height: Int(size.height) * 2, bitsPerComponent: 8,
                bytesPerRow: Int(size.width) * 8, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage()
        })
        let swiftUI = device.padding(Self.room)
        let metal = ZStack {
            Image(decorative: frame, scale: 2).frame(width: size.width, height: size.height)
            device.environment(\.pocketDropShadow, false).environment(\.pocketShadowCopy, true)
        }
        // On the bottom corners' arcs, just outside them, beside the device and on the bottom edge.
        let points = [(10, h - 10), (8, h - 8), (w - 10, h - 10), (w - 8, h - 8), (2, h - 30), (w - 2, h - 30), (w / 2, h - 1), (w / 2, h + 1),
                      (w / 2, h + 20), (-10, h / 2), (w + 10, h / 2)]
        var report: [String] = [], worst = 0.0
        for ground in [0.9, 0.1] {
            let own = try picture(swiftUI, ground: ground), over = try picture(metal, ground: ground)
            for (x, y) in points {
                let a = own.mean(x + r, y + r), b = over.mean(x + r, y + r)
                let d = max(abs(a.x - b.x), abs(a.y - b.y), abs(a.z - b.z))
                worst = max(worst, d)
                report.append("ground \(ground) at \(x),\(y): SwiftUI \(Int(a.y.rounded())) Metal \(Int(b.y.rounded()))")
            }
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            let ground = Color(.sRGB, red: 0.9, green: 0.9, blue: 0.9)
            for (kind, view) in [("swiftui", AnyView(swiftUI)), ("metal", AnyView(metal))] {
                for scale in [1, 2] {
                    let shot = ImageRenderer(content: view.background(ground))
                    shot.scale = CGFloat(scale)
                    if let image = shot.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("rest-shadow-\(name)-\(kind)-\(scale)x.png"))
                    }
                }
            }
        }
        let text = report.joined(separator: "\n")
        print("K3DDropShadowTests rest edge \(name) worst \(worst):\n\(text)")
        #expect(worst <= 3, "\(name): worst \(worst)\n\(text)")
    }
}
