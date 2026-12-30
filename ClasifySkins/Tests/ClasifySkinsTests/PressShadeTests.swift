import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-444: the shade under a press and a turn of the iPhone's wheel comes from the wheel's own color.
/// Pictures for Designer 2's MATCH: `press-shade-<wheel>-<press|turn>.png` (the Pro Max's 308 point
/// wheel, 2x) and `-1x`.
@Suite @MainActor struct PressShadeTests {
    nonisolated static let side: CGFloat = 308, button = side * PhoneLook.buttonShare / 2, pad: CGFloat = 12

    /// The spec's table: the wheel's top color, then the factors of a press and of a turn, 0 to 255.
    nonisolated static let table: [(UInt32, [Int], [Int])] = [
        (0x242424, [148, 148, 148], [138, 138, 138]), (0x202123, [144, 145, 148], [133, 135, 137]),
        (0xffffff, [222, 222, 222], [219, 219, 219]), (0xa11d1a, [185, 116, 123], [178, 102, 110]),
        (0xe0701a, [207, 200, 108], [202, 194, 92]), (0xf2c94c, [217, 215, 199], [213, 211, 194]),
        (0x2a8f4c, [159, 196, 187], [150, 191, 180]), (0xa9dcc3, [214, 216, 215], [210, 212, 211]),
        (0x2b62c9, [164, 185, 194], [155, 178, 188]), (0x6a3fa0, [181, 169, 186], [174, 161, 179]),
        (0xf2b8c6, [216, 214, 215], [212, 210, 211]), (0x1b2440, [135, 147, 164], [124, 137, 155]),
        (0x363b4f, [157, 159, 166], [148, 150, 158]), (0x0000ff, [255, 255, 188], [255, 255, 181]),
        (0x000000, [255, 255, 255], [255, 255, 255]),
    ]

    @Test func theFactorsAreTheSpecs() {
        for (wheel, press, turn) in Self.table {
            for (want, isTurn) in [(press, false), (turn, true)] {
                let got = PressShade.factor(wheel, turn: isTurn).map { Int(($0 * 255).rounded()) }
                #expect(got == want, "\(String(wheel, radix: 16)), turn \(isTurn): \(got)")
            }
        }
    }

    static func custom(_ color: UInt32) -> ClickWheel.Flat {
        .phone(parts: .of(.custom, custom: CustomBody(wheel: BodyColor(code: color))))
    }
    static let wheels: [(String, ClickWheel.Flat)] = [
        ("red", .phone(parts: .of(.invisibleRed))), ("pink", custom(0xf2b8c6)), ("yellow", custom(0xf2c94c)),
        ("blue", custom(0x2b62c9)), ("black", .phone(parts: .of(.invisible))), ("white", .phone(parts: .of(.silver))),
        ("black-on-metal", .phone(parts: .of(.graphite))),
    ]

    func wheel(_ flat: ClickWheel.Flat, _ lean: ClickWheel.Lean = .init()) -> some View {
        ClickWheel(
            input: { _ in }, color: .black, catchesScroll: false, wheelSize: Self.side, buttonRadius: Self.button,
            labelSpots: ClickWheel.labelSpots(size: Self.side), flat: flat, pressAreas: .quarters, lean: lean)
    }

    /// Drawn on black, `pad` points round the wheel, as sRGB bytes.
    func draw(_ view: some View, _ name: String? = nil, scale: Int = 2) throws -> [UInt8] {
        let renderer = ImageRenderer(content: view.padding(Self.pad).background(Color.black).environment(\.displayScale, CGFloat(scale)))
        renderer.scale = CGFloat(scale)
        let image = try #require(renderer.cgImage)
        if let name, let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("press-shade-\(name)\(scale == 1 ? "-1x" : "").png"))
        }
        let width = Int(Self.side + 2 * Self.pad) * scale
        #expect(image.width == width && image.height == width)
        var bytes = [UInt8](repeating: 0, count: width * width * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: &bytes, width: width, height: width, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: width))
        return bytes
    }

    /// The color at a point of the wheel's box, in a 2x picture.
    func at(_ bytes: [UInt8], _ x: CGFloat, _ y: CGFloat) -> [Double] {
        let width = Int(Self.side + 2 * Self.pad) * 2, i = (Int((y + Self.pad) * 2) * width + Int((x + Self.pad) * 2)) * 4
        return (0..<3).map { Double(bytes[i + $0]) }
    }

    /// Under the finger, up and right between MENU and Next, the ring has its own color times the
    /// factor; the center button and the far side stay as they are. No tilt here, so the pixels keep
    /// their places.
    @Test func theRingTakesItsOwnColorDarkerUnderTheFinger() throws {
        let finger = CGPoint(x: Self.side * 0.76, y: Self.side * 0.24), middle = Self.side / 2
        for (name, flat) in Self.wheels {
            let rest = try draw(wheel(flat))
            for turn in [false, true] {
                var lean: ClickWheel.Lean = turn ? .turn(at: finger, size: Self.side) : .press(at: finger, size: Self.side)
                (lean.degrees, lean.scale) = (0, 1)
                let down = try draw(wheel(flat, lean)), spot = turn ? lean.turnSpot : lean.pressSpot
                let (x, y) = (spot.x * Self.side, spot.y * Self.side)
                let want = zip(at(rest, x, y), PressShade.factor(flat.top, turn: turn)).map { $0 * $1 }, got = at(down, x, y)
                #expect(zip(got, want).allSatisfy { abs($0 - $1) <= 4 }, "\(name), turn \(turn): \(got), want \(want)")
                #expect(at(down, middle, middle) == at(rest, middle, middle), "\(name): the center")
                #expect(at(down, middle + Self.button * 0.65, middle - Self.button * 0.65)
                    == at(rest, middle + Self.button * 0.65, middle - Self.button * 0.65), "\(name): the center's near side")
                #expect(at(down, Self.side * 0.24, Self.side * 0.76) == at(rest, Self.side * 0.24, Self.side * 0.76), "\(name): the far side")
            }
        }
    }

    /// The shade before CLA-444: black, 40 % for a press and 45 % for a turn, x 0.32 on a light wheel.
    /// Over the wheel at rest, under the center.
    private struct OldShade: View {
        let lean: ClickWheel.Lean, light: Bool

        var body: some View {
            let turn = lean.turn > 0, spot = turn ? lean.turnSpot : lean.pressSpot, side = PressShadeTests.side
            let far = hypot(side * max(spot.x, 1 - spot.x), side * max(spot.y, 1 - spot.y))
            Circle()
                .fill(RadialGradient(colors: [.black.opacity(turn ? 0.45 : 0.40), .black.opacity(0)], center: spot, startRadius: 0,
                                     endRadius: (turn ? 0.44 : 0.58) * far))
                .opacity(light ? 0.32 : 1)
                .frame(width: side, height: side)
        }
    }

    /// Black and white look as they did: every pixel of the ring, its marks too, against the old
    /// shade, with the finger on Next and on MENU. The far pixels show that nothing else moved.
    @Test func blackAndWhiteLookAsBefore() throws {
        let fingers = [CGPoint(x: Self.side * 0.9, y: Self.side / 2), CGPoint(x: Self.side / 2, y: Self.side * 0.1)]
        // The spec's own factors are 3 levels apart on the black wheel's marks; 2 is the drawing's rounding.
        for (name, light, limit) in [("black", false, 5), ("white", true, 3)] {
            let flat = try #require(Self.wheels.first { $0.0 == name }).1
            for finger in fingers {
                for turn in [false, true] {
                    var lean: ClickWheel.Lean = turn ? .turn(at: finger, size: Self.side) : .press(at: finger, size: Self.side)
                    (lean.degrees, lean.scale) = (0, 1)
                    let new = try draw(wheel(flat, lean)), old = try draw(wheel(flat).overlay { OldShade(lean: lean, light: light) })
                    let gap = worst(new, old)
                    print("press shade \(name), turn \(turn): at most \(gap) levels from before")
                    #expect(gap <= limit, "\(name), turn \(turn): \(gap) levels")
                }
            }
        }
    }

    /// The largest difference of one channel on the ring: outside the center, inside the rim's soft edge.
    func worst(_ a: [UInt8], _ b: [UInt8]) -> Int {
        let width = Int(Self.side + 2 * Self.pad) * 2, half = Double(width) / 2
        var most = 0
        for y in 0..<width {
            for x in 0..<width {
                let r = hypot(Double(x) + 0.5 - half, Double(y) + 0.5 - half) / 2
                guard r > Self.button + 1, r < Self.side / 2 - 1 else { continue }
                for c in 0..<3 { most = max(most, abs(Int(a[(y * width + x) * 4 + c]) - Int(b[(y * width + x) * 4 + c]))) }
            }
        }
        return most
    }

    /// The pictures: Next pressed, and a turn at the lower right, with their tilt.
    @Test func picturesForTheDesignCheck() throws {
        for (name, flat) in Self.wheels {
            for scale in [2, 1] {
                _ = try draw(wheel(flat, .press(at: CGPoint(x: Self.side * 0.9, y: Self.side / 2), size: Self.side)), "\(name)-press", scale: scale)
                _ = try draw(wheel(flat, .turn(at: CGPoint(x: Self.side * 0.78, y: Self.side * 0.78), size: Self.side)), "\(name)-turn", scale: scale)
            }
        }
    }
}
