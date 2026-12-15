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
@Suite(.timed) @MainActor struct K3DNanoMatchTests {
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
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theSilverNanoMatchesTheSilverClassic() throws {
        let bodies: [(String, K3DBody, K3DBody.NanoColor?)] = [("classic", .classic, nil), ("nano", .nano(.silver), .silver)]
        var flat: [String: [Int]] = [:]
        for (name, body, nano) in bodies {
            let shot = try #require(Self.snapshot(nano))
            #expect(shot.width == Int(body.width) * 2 && shot.height == Int(body.height) * 2, "\(name)")
            let w = shot.width, bytes = Self.bgra(shot)
            save(bytes, w, shot.height, "nano-match-\(name)-2d")
            print("nano match \(name) 2d: \(Self.profile(bytes, w, body, x0: 0, y0: 0))")
            flat[name] = [
                Self.gray(bytes, w, body.width / 2, 6), Self.gray(bytes, w, 12, body.height * 0.55),
                Self.gray(bytes, w, body.width / 2, body.height - 8), Self.gray(bytes, w, body.width / 2, body.height - 1.25),
            ]
            let renderer = try #require(name == "classic" ? K3DRenderer.shared : K3DRenderer(body: body))
            let canvas = CGSize(width: body.width + 2 * Self.margin, height: body.height + 2 * Self.margin)
            var last: [UInt8]?
            for angle in Self.angles {
                let frame = try #require(renderer.image(K3DPose(angle: angle), screen: shot, size: canvas, scale: 2))
                let cw = Int(canvas.width) * 2
                save(frame, cw, Int(canvas.height) * 2, "nano-match-\(name)-3d-\(angle)")
                print("nano match \(name) 3d \(angle): \(Self.profile(frame, cw, body, x0: Self.margin, y0: Self.margin))")
                if angle == 0 {  // at rest the 3D front is the 2D picture
                    #expect(abs(Self.gray(frame, cw, Self.margin + 12, Self.margin + body.height * 0.55) - (flat[name]?[1] ?? 0)) <= 1)
                }
                if let last, angle <= 2 {  // the fade frames: no step (the outline moves a little each frame)
                    var sum = 0, n = 0
                    for i in stride(from: 0, to: frame.count, by: 8) where frame[i + 3] == 255 && last[i + 3] == 255 {
                        sum += (0..<3).map { abs(Int(frame[i + $0]) - Int(last[i + $0])) }.max() ?? 0
                        n += 1
                    }
                    print("nano match \(name) step to \(angle): mean \(Double(sum) / Double(max(n, 1)))")
                }
                last = frame
            }
        }
        let classic = try #require(flat["classic"]), nano = try #require(flat["nano"])
        for (c, n) in zip(classic, nano) { #expect(abs(c - n) <= 3, "classic \(classic) nano \(nano)") }
    }

    /// Every nano color at rest, 2D and 3D, for the PR.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func everyNanoColorAtRest() throws {
        for color in K3DBody.NanoColor.allCases {
            let body = K3DBody.nano(color), shot = try #require(Self.snapshot(color))
            save(Self.bgra(shot), shot.width, shot.height, "nano-match-\(color)-2d")
            let renderer = try #require(K3DRenderer(body: body))
            let canvas = CGSize(width: body.width + 2 * Self.margin, height: body.height + 2 * Self.margin)
            for angle in [0.0, 30] {
                let frame = try #require(renderer.image(K3DPose(angle: angle, black: color == .black), screen: shot, size: canvas, scale: 2))
                save(frame, Int(canvas.width) * 2, Int(canvas.height) * 2, "nano-match-\(color)-3d-\(Int(angle))")
            }
        }
    }

    /// CLA-196 (Jason 16:32 JST 12-03: "consistent with classic"): with the nano chosen, the setup
    /// screens' small device is the nano in its color, as wide as the classic's small device and
    /// standing on the same floor, with the same glow and cable. PNGs: Hello, the color pick and
    /// log in, for the classic, the silver nano and the pink nano.
    @Test func theSetupScreensShowTheSmallNano() throws {
        func preview(_ nano: K3DBody.NanoColor?) throws -> (bytes: [UInt8], w: Int) {
            let view = SetupPreview(color: .silver, device: nano == nil ? .classic : .nano, screen: .hello, cable: .on)
                .frame(width: 150, height: 225)  // the side of a setup screen
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            return (Self.bgra(image), image.width)
        }
        // The device's box starts at (20, 17.5) in the 150 x 225 side; the classic fills it. The
        // body is neutral gray; the glow behind it is blue (#d6e2ec at its edge).
        func isBody(_ p: (bytes: [UInt8], w: Int), _ x: Double, _ y: Double) -> Bool {
            let i = (Int((17.5 + y) * 2) * p.w + Int((20 + x) * 2)) * 4
            return Int(p.bytes[i]) - Int(p.bytes[i + 2]) < 6  // BGRA: blue minus red
        }
        let classic = try preview(nil), nano = try preview(.silver)
        #expect(isBody(classic, 3, 12) && !isBody(nano, 3, 12))  // the nano is shorter: glow above it (left of the screen)
        #expect(isBody(classic, 55, 178) && isBody(nano, 55, 178))  // both stand on the same floor
        #expect(isBody(nano, 2, 150) && !isBody(nano, -2, 150))  // and are as wide
        var state = AppState.silver
        state.restoring = false
        var hello = AppState.silver
        hello.stack = [Frame(screen: .hello)]
        var color = AppState.silver
        color.stack = [Frame(screen: .color)]
        color.top.sel = 1
        for nano: K3DBody.NanoColor? in [nil, .silver, .pink] {
            for (name, s, time) in [("login", state, 1.0), ("hello", hello, 18.2), ("color", color, 10)] {
                var shown = Self.on(s, nano)
                if name == "color", nano != nil { shown.top.sel = DeviceColor.allCases.firstIndex(of: shown.nanoColor) ?? 1 }  // the color selected
                let skin = PocketSkin(state: shown, interactive: false).environment(\.animationTime, time)
                let renderer = ImageRenderer(content: skin)
                renderer.scale = 2
                let image = try #require(renderer.cgImage)
                save(Self.bgra(image), image.width, image.height, "nano-setup-\(name)-\(nano?.rawValue ?? "classic")")
            }
        }
    }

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
