import CoreGraphics
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-196: the test switch `nano.try`. Each color turns it on; any other value, or none, is off.
@Suite struct K3DTryTests {
    @Test(arguments: ["silver", "black", "pink", "blue", "green", "red"])
    func eachColorTurnsTheNanoOn(_ value: String) {
        let color = K3DTry.color(value)
        #expect(color?.rawValue == value)
        #expect(color.map { K3DBody.nano($0) } == K3DBody.nano(K3DBody.NanoColor(rawValue: value)!))
    }

    @Test(arguments: [nil, "", "Pink", " pink", "gold", "true", "1", "classic"] as [String?])
    func noValueOrAnyOtherValueIsOff(_ value: String?) {
        #expect(K3DTry.color(value) == nil)
    }

    /// Off on the test Mac: the renderer draws the classic, and the device's own color is used.
    @Test func offTheClassicAndItsOwnColor() {
        #expect(K3DTry.key == "nano.try")
        #expect(K3DTry.nano == nil && K3DTry.body == .classic)
        #expect(K3DTry.black(true) && !K3DTry.black(false))
    }

    /// The nano has no parts, so `K3DFlip.canOpen` is false with it on: no take-apart.
    @Test func theNanoCannotComeApart() {
        #expect(K3DBody.classic.hasParts)
        for color in K3DBody.NanoColor.allCases { #expect(!K3DBody.nano(color).hasParts) }
    }

    /// The 3D body's shadow comes from the drawn body: the nano's front is 22 pt wider and 95 pt
    /// shorter than the classic's. Each is centered in its own frame, the drawn body's size (the
    /// window follows the body). The classic is as before.
    @Test @MainActor func theShadowOutlineFollowsTheBody() {
        func box(_ body: K3DBody) -> CGRect {
            K3DShadow.polygon(K3DShadow.outlineHull(angle: 0, lift: 0, drop: 0, body: body)).boundingRect
        }
        let classic = box(.classic), nano = box(.nano(.pink))
        #expect(classic == box(K3DTry.body))
        #expect(abs((nano.width - classic.width) - 22) < 3 && abs((classic.height - nano.height) - 95) < 6)
        let n = K3DBody.nano(.pink).size, c = K3DBody.classic.size
        #expect(abs((nano.midX - n.width / 2) - (classic.midX - c.width / 2)) < 0.5)
        #expect(abs((nano.midY - n.height / 2) - (classic.midY - c.height / 2)) < 0.5)
    }

    // CLA-196, the nano at rest. With the switch off nothing moves: the classic's numbers.

    @Test @MainActor func offTheClassicNumbersDoNotMove() {
        #expect(PocketSkin.size == PocketSkin.classicSize && PocketSkin.classicSize == CGSize(width: 366, height: 613))
        // The 2D classic's screen (25.8 + 6.6 down, centered) and wheel (321 down, 225 wide).
        #expect(K3DTry.lcd(.classic) == CGRect(x: 33, y: 32.5, width: 300, height: 225))
        let wheel = K3DTry.wheel(.classic)
        #expect(abs(wheel.box.minX - 70.5) < 1e-9 && abs(wheel.box.minY - 321) < 1e-9 && abs(wheel.box.width - ClickWheel.size) < 1e-9)
        #expect(abs(wheel.button - ClickWheel.centerRadius) < 1e-9)
        #expect(K3DTextures.lcd(.classic) == K3DTextures.lcd)
        // The screen: 300 x 225, the list 206 under the 19 pt title bar (CLA-196: 224 and 205 on the nano).
        #expect(Pocket.screenWidth == 300 && Pocket.screenHeight == 225 && Pocket.listHeight == 206)
        #expect(Pocket.screenHeight == K3DTry.lcd(.classic).height && PocketAbout.thumb(Pocket.screenHeight) == 206 / 327.5)
        // The About drag area, as it was built by hand.
        var old = Path(roundedRect: CGRect(x: 0, y: 0, width: 366, height: 613), cornerRadius: 34)
        old.addRoundedRect(in: CGRect(x: 26.5, y: 26, width: 313, height: 238.5), cornerSize: CGSize(width: 7, height: 7))
        old.addEllipse(in: CGRect(x: 183 - 112.8, y: 433.5 - 112.8, width: 225.6, height: 225.6))
        #expect(K3DShowroom.casePath == old)
        // The camera: 1 pt per pt at the classic's front.
        let size = CGSize(width: 500, height: 700), center = CGPoint(x: 250, y: 350)
        #expect(K3DRenderer.projection(size: size, center: center) == K3DRenderer.projection(size: size, center: center, depth: 68))
    }

    @Test @MainActor func theNanoSpotsComeFromItsBody() {
        let nano = K3DBody.nano(.pink)
        #expect(K3DTry.lcd(nano) == CGRect(x: 44, y: 40, width: 300, height: 224))
        let wheel = K3DTry.wheel(nano)
        #expect(abs(wheel.box.midX - 194) < 1e-9 && abs(wheel.box.midY - 388) < 1e-9 && abs(wheel.box.width - 197) < 1e-9)
        #expect(abs(wheel.button - 47.8) < 1e-9)
        let shader = K3DShader.shader(for: nano)
        #expect(shader.contains("float2(308.0, 438.0)") && shader.contains("ss(80.5, 79.0, length(max(cq, 0.0)))"))
        #expect(!shader.contains("float2(298.0, 545.0)"))
    }

    /// The nano's wheel input: its bigger button, and the keys where its wheel has them.
    @Test @MainActor func theNanoWheelInputFollowsItsWheel() {
        let size: CGFloat = 197, button: CGFloat = 47.8, c = size / 2
        #expect(ClickWheel.zone(at: CGPoint(x: c + 45, y: c), size: size, centerRadius: button) == .center)
        #expect(ClickWheel.zone(at: CGPoint(x: 112.5 + 45, y: 112.5)) != .center)  // the classic's button is 40.8
        #expect(ClickWheel.zone(at: CGPoint(x: c, y: 12), size: size, centerRadius: button) == .menu)
        #expect(ClickWheel.zone(at: CGPoint(x: c, y: size - 12), size: size, centerRadius: button) == .play)
        #expect(ClickWheel.zone(at: CGPoint(x: 15, y: c), size: size, centerRadius: button) == .prev)
        #expect(ClickWheel.zone(at: CGPoint(x: size - 15, y: c), size: size, centerRadius: button) == .next)
        #expect(ClickWheel.zone(at: CGPoint(x: c + 99, y: c), size: size, centerRadius: button) == nil)
    }

    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    /// The 3D nano at rest is the 2D nano's size: 388 x 518 at 2x, on a larger canvas.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) @MainActor func theNanoAtRestIsItsOwnSize() throws {
        let renderer = try #require(K3DRenderer(body: .nano(.pink)))
        let canvas = CGSize(width: 440, height: 570), w = 880, h = 1140
        let bytes = try #require(renderer.image(K3DPose(), screen: nil, size: canvas, scale: 2))
        let box = Self.opaqueBox(bytes, w, h)
        #expect(abs(box.width - 776) <= 3 && abs(box.height - 1036) <= 3, "\(box)")
    }

    /// The nano's 3D front at rest shows the 2D picture (the 2D layer), as the classic's does:
    /// a red picture makes the plate red.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) @MainActor func theNanoFrontShowsThe2DPicture() throws {
        let renderer = try #require(K3DRenderer(body: .nano(.silver)))
        let size = CGSize(width: 388, height: 518)
        let red = try #require(Self.solid(width: 776, height: 1036))
        let bytes = try #require(renderer.image(K3DPose(), screen: red, size: size, scale: 2))
        let i = (600 * 776 + 40) * 4  // the plate left of the wheel, BGRA
        #expect(bytes[i + 2] > 200 && bytes[i + 1] < 60 && bytes[i] < 60, "\(bytes[i ..< i + 4])")
    }

    static func opaqueBox(_ bytes: [UInt8], _ w: Int, _ h: Int) -> CGRect {
        var x0 = w, y0 = h, x1 = -1, y1 = -1
        for y in 0..<h {
            for x in 0..<w where bytes[(y * w + x) * 4 + 3] > 127 {
                x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
            }
        }
        return CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)
    }

    static func solid(width: Int, height: Int) -> CGImage? {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context?.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context?.makeImage()
    }

    /// The nano's wheel is the classic's, drawn at its size: a key under the pointer changes only
    /// its own label, in place, at the 3D model's spot (no offset light edge). A pressed button
    /// darkens the button.
    @Test @MainActor func theNanoWheelLabelsChangeInPlace() throws {
        func pixels(_ hovered: ClickWheel.Zone?, pressed: ClickWheel.Zone? = nil) throws -> [UInt8] {
            let wheel = ClickWheel(
                input: { _ in }, catchesScroll: false, pressed: pressed, hovered: hovered, wheelSize: 197, buttonRadius: 47.8,
                labelSpots: K3DTry.nanoLabels)
            let renderer = ImageRenderer(content: wheel)
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            #expect(image.width == 394 && image.height == 394)
            var bytes = [UInt8](repeating: 0, count: 394 * 394 * 4)
            let context = try #require(CGContext(
                data: &bytes, width: 394, height: 394, bitsPerComponent: 8, bytesPerRow: 394 * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 394, height: 394))
            return bytes
        }
        let rest = try pixels(nil)
        let ink: [ClickWheel.Zone: CGPoint] = [  // the 3D model's labels, on k3d-nano-front.png
            .menu: CGPoint(x: 99, y: 15.75), .play: CGPoint(x: 98.25, y: 180.75),
            .prev: CGPoint(x: 21.75, y: 98.75), .next: CGPoint(x: 176.25, y: 98.75),
        ]
        for (zone, spot) in ink {
            let hover = try pixels(zone)
            var x0 = 394, y0 = 394, x1 = -1, y1 = -1
            for p in 0..<(394 * 394) where (0..<3).contains(where: { abs(Int(rest[p * 4 + $0]) - Int(hover[p * 4 + $0])) > 2 }) {
                x0 = min(x0, p % 394); x1 = max(x1, p % 394); y0 = min(y0, p / 394); y1 = max(y1, p / 394)
            }
            #expect(x1 >= 0, "\(zone)")
            let center = CGPoint(x: Double(x0 + x1 + 1) / 4, y: Double(y0 + y1 + 1) / 4)
            #expect(abs(center.x - spot.x) <= 0.5 && abs(center.y - spot.y) <= 0.5, "\(zone): \(center) vs \(spot)")
        }
        let button = try pixels(nil, pressed: .center), mid = (197 * 394 + 197) * 4
        #expect(button[mid] < rest[mid])
    }
}
