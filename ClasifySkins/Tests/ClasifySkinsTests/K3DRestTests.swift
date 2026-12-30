import AppKit
import ClasifyCore
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-101: at the end of a turn to the front, the K.3D.8 body at rest
/// crossfades to card BL's 2D device in 0.1 s. The two must look the same there, or the fade
/// shows a jump. Points are in device points, read at 2x.
///
/// The limit is 10 of 255 per channel, on 9 x 9 point means (the grain averages out). Card BL
/// was made to match K.3D.7 straight on: on the mock's own render
/// (`k3d7-spike/reference/exact_*_0_0.png`) BL's values are within 3 at these points. The other
/// 7 are for Metal against WebGL: the mock's camera draws the face 1.3% larger, and the
/// mipmaps filter a little differently.
///
/// Both pictures are read the same way: the 3D frame is shown as a SwiftUI image and drawn
/// with the same `ImageRenderer` as the 2D device. A first run read the 2D through
/// `ImageRenderer` and the 3D as raw bytes, and every 2D value came out lighter (#2a2c2e read
/// as #373a3c), while the 3D matched the mock's render within 1.
///
/// The tests show as skipped where the machine has no Metal device. Where it has one, a
/// renderer that fails to load fails the test.
@Suite @MainActor struct K3DRestTests {
    static let limit = 10
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    struct Pixels {
        let width: Int
        let read: (Int, Int) -> (r: Int, g: Int, b: Int)

        /// The mean of 9 x 9 points around a point.
        func mean(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
            var sum = (r: 0, g: 0, b: 0)
            for dy in -4...4 {
                for dx in -4...4 {
                    let c = read((x + dx) * 2, (y + dy) * 2)
                    sum.r += c.r; sum.g += c.g; sum.b += c.b
                }
            }
            return (sum.r / 81, sum.g / 81, sum.b / 81)
        }

        /// The first row, in pixels from the top, between `rows` where a pixel in `columns` is
        /// darker than `green`: the top of the MENU label.
        func firstDark(rows: Range<Int>, columns: Range<Int>, green: Int) -> Int? {
            rows.first { y in columns.contains { read($0, y).g < green } }
        }
    }

    /// The view drawn at 2x by `ImageRenderer`, read as sRGB.
    func pixels<V: View>(_ view: V, _ name: String) throws -> Pixels {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        save(bitmap, name)
        return Pixels(width: bitmap.pixelsWide) { x, y in
            let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .clear
            return (Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
        }
    }

    func flat(_ state: AppState, _ name: String) throws -> Pixels {
        try pixels(PocketSkin(state: state, interactive: false), name)
    }

    func rest(_ renderer: K3DRenderer, _ state: AppState, _ name: String) throws -> Pixels {
        try pixels(restImage(renderer, state), name)
    }

    /// The 3D rest frame as a SwiftUI image the size of the device.
    func restImage(_ renderer: K3DRenderer, _ state: AppState) throws -> some View {
        let size = PocketSkin.size, w = Int(size.width) * 2, h = Int(size.height) * 2
        var bytes = try #require(renderer.image(
            K3DPose(black: state.deviceColor == .black), screen: K3DSpike.snapshot(state), size: size, scale: 2))
        #expect(bytes.count == w * h * 4)
        // Premultiplied BGRA, rows from the top, in sRGB: the Metal view's color space.
        let image = try #require(bytes.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage()
        })
        return Image(decorative: image, scale: 2).frame(width: size.width, height: size.height)
    }

    func save(_ bitmap: NSBitmapImageRep, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
              let png = bitmap.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("pocket-\(name).png"))
    }

    func near(_ a: (r: Int, g: Int, b: Int), _ b: (r: Int, g: Int, b: Int)) -> Bool {
        abs(a.r - b.r) <= Self.limit && abs(a.g - b.g) <= Self.limit && abs(a.b - b.b) <= Self.limit
    }

    /// The test points: the body between the screen and the wheel and low down, the wheel, the
    /// center button, and the body left and right of the wheel. Card BL v3 matches K.3D.8, so
    /// both colors compare the 2D device with the 3D rest frame. (Until v3, Black compared the
    /// 3D frame with the K.3D.8 mock's values.)
    static let points = [(183, 290), (183, 560), (183, 381), (183, 433), (60, 450), (306, 450)]


    /// The 3D texture's MENU label is where the app draws it: its top within 1 pt.

    /// Halfway through the crossfade (build 166 showed a grey blink there), the flat device
    /// over the 3D rest frame is the average of the two: the screen, MENU, the body and the
    /// wheel. The same fade with no compositing group, each layer at half opacity on its
    /// own, dims it: that check shows the cause of the blink.

    /// Shadow option 1 (Jason 17:30 JST 11-14): at the turn's first frame the 3D flip's shadow
    /// takes over from the 2D device's own. Straight on, they must be the same, or the shadow
    /// steps where they hand over (build 194: it dipped, then lightened). The 2D device with
    /// its shadow, against the same device with its shadow off over `K3DShadow` at angle 0,
    /// on a light ground, in the window's margins: below, to the sides, and the corners.

    /// CLA-119 (build 249: a light line just outside the 3D device): where the shadow is cut
    /// away (the outline less its band under the edge), the 3D body is fully opaque at every
    /// pose, so no pixel between the body's edge and the shadow shows the desktop.

    /// Metal calls the first frame's presented handler on its own queue. Build 168 crashed
    /// there: the handler was main-actor code, and Swift stops the app when such code runs off
    /// the main queue. Called from another queue, the handler must not stop the app, and the
    /// view still learns of its first frame on the main actor.

    /// Until the Metal view has shown its first frame, the 2D device stays opaque, so nothing
    /// shows through it (build 167 showed the desktop for 2 frames at each click). Here the 3D
    /// body is plain red: any of it in the picture means the device was see-through.
}
