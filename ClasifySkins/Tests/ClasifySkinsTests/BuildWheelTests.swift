import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408, part B: the wheel, its marks and the center button of the five builds, on the Pro
/// Max's 308 point wheel. Pictures for Designer 2: `build-wheel-<build>-<state>.png` in
/// `SNAPSHOT_DIR`, at the phone's 3 pixels a point.
@Suite @MainActor struct BuildWheelTests {
    nonisolated static let side: CGFloat = 308, scale = 3
    nonisolated static let button = side * PhoneLook.buttonShare / 2
    /// The spec's five finished builds, by name: Custom has a wheel of its own.
    nonisolated static let finished: [BodyBuild] = [.invisible, .invisibleRed, .graphite, .silver, .silverBlack]
    nonisolated static let flush: [BodyBuild] = [.graphite, .silver, .silverBlack]

    /// A picture as sRGB bytes. `at` takes points from the wheel's middle (y down).
    struct Shot {
        let bytes: [UInt8], width: Int, height: Int

        /// The mean color of `reach` pixels each way: it takes the button's noise out.
        func at(_ x: CGFloat, _ y: CGFloat, reach: Int = 0) -> [Double] {
            let s = CGFloat(BuildWheelTests.scale)
            let px = Int(CGFloat(width) / 2 + x * s), py = Int(CGFloat(height) / 2 + y * s)
            var sum = [0.0, 0.0, 0.0]
            for j in (py - reach)...(py + reach) {
                for i in (px - reach)...(px + reach) { for c in 0..<3 { sum[c] += Double(bytes[(j * width + i) * 4 + c]) } }
            }
            let count = Double((2 * reach + 1) * (2 * reach + 1))
            return sum.map { $0 / count }
        }
    }

    func draw(_ view: some View, _ name: String? = nil, time: Double = 1.7) throws -> Shot {
        let scale = CGFloat(Self.scale)
        let renderer = ImageRenderer(content: view.background(Color(hex: 0x808080))
            .environment(\.animationTime, time).environment(\.displayScale, scale))
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        if let name, let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("build-wheel-\(name).png"))
        }
        // Drawn into sRGB bytes: `colorAt` shifts the dark greys.
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: &bytes, width: image.width, height: image.height, bitsPerComponent: 8,
                                             bytesPerRow: image.width * 4, space: space,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Shot(bytes: bytes, width: image.width, height: image.height)
    }

    func wheel(_ build: BodyBuild, pressed: ClickWheel.Zone? = nil, glow: Bool = false, tour: [ClickWheel.Zone] = [],
               lean: ClickWheel.Lean = .init()) -> some View {
        ClickWheel(
            input: { _ in }, color: .black, catchesScroll: false, glowFrom: glow ? 0 : nil,
            label: tour.isEmpty ? nil : ClickWheel.LabelGlow(zones: tour, from: 0, breathes: true), pressed: pressed, wheelSize: Self.side,
            buttonRadius: Self.button, labelSpots: ClickWheel.labelSpots(size: Self.side), flat: .phone(parts: .of(build)),
            pressAreas: .quarters, lean: lean, centerLight: glow)
    }


    @Test func eachBuildsWheelReadsItsParts() {
        let flats = Self.finished.map { ClickWheel.Flat.phone(parts: .of($0)) }
        #expect(flats.map(\.flush) == [false, false, true, true, true])
        #expect(flats.map(\.centerPart) == [.built, .built, .graphite, .silver, .silver])
        #expect(flats.map(\.hint) == [.white, .white, .white, .blue, .white], "only the white wheel has blue hints")
        for color in WheelColor.allCases {  // today's wheels keep today's drawing
            let flat = ClickWheel.Flat.phone(color: color)
            #expect(!flat.flush && flat.centerPart == .built && flat.hint == .white, "\(color)")
        }
        #expect(flats.map(\.top) == [0x242424, 0xa11d1a, 0x202123, 0xffffff, 0x202123])  // CLA-444: the shade's color
        // The two sides of luminance 0.6: grey 202 is 0.599, grey 203 is 0.606.
        #expect(!ClickWheel.Flat.isLight(0xcacaca) && ClickWheel.Flat.isLight(0xcbcbcb))
        #expect(!ClickWheel.Flat.isLight(0xbabec1), "today's Silver wheel is not light")
        var parts = BuildParts.of(.silver)
        parts.wheel = .init(top: 0xcacaca, bottom: 0xcacaca, flush: true)
        #expect(ClickWheel.Flat.phone(parts: parts).hint == .white)
        parts.wheel = .init(top: 0xcbcbcb, bottom: 0xcbcbcb, flush: true)
        #expect(ClickWheel.Flat.phone(parts: parts).hint == .blue)
    }

    /// The dark spot under a press and a turn is 13 and 14 % on the white wheel, not 40 and 45 %.
    /// CLA-444: `PressShade` gives this now, with no rule for light wheels.
    @Test func thePressSpotIsWeakerOnTheWhiteWheel() throws {
        let out = Self.side * 0.36, finger = CGPoint(x: Self.side / 2 + out, y: Self.side / 2)
        for (name, lean, share) in [("press-next", ClickWheel.Lean.press(at: finger, size: Self.side), 0.40),
                                    ("turn", ClickWheel.Lean.turn(at: finger, size: Self.side), 0.45)] {
            // The darkest place, as a part of the same wheel at rest.
            func darkest(_ build: BodyBuild) throws -> Double {
                let shot = try draw(wheel(build, lean: lean), "\(build.title)-\(name)"), rest = try draw(wheel(build))
                let row = stride(from: Self.button + 4, through: Self.side / 2 - 10, by: 1).map { shot.at($0, 30)[0] / rest.at($0, 30)[0] }
                return row.min() ?? -1
            }
            // 30 points beside the spot's middle, clear of the Next mark: a little under full strength.
            let white = try darkest(.silver), black = try darkest(.silverBlack)
            #expect(white > 1 - share * 0.32 - 0.02 && white < 0.95, "\(name) white \(white)")
            #expect(black < 1 - share * 0.6, "\(name) black \(black)")
        }
    }

    /// The Mac's own wheel (card BL) at the phone's sizes.
    func macWheel(_ color: DeviceColor, pressed: ClickWheel.Zone? = nil) -> some View {
        ClickWheel(input: { _ in }, color: color, catchesScroll: false, pressed: pressed, wheelSize: Self.side,
                   buttonRadius: Self.button, labelSpots: ClickWheel.labelSpots(size: Self.side))
    }

    /// CLA-445: the ring and the center button of the metal builds are the Mac's, pixel for pixel, at
    /// every place that no mark covers: the rings, the soft shades and the rim too.
    @Test func theMetalBuildsHaveTheMacsWheelAndCenter() throws {
        let mac = [DeviceColor.black: try draw(macWheel(.black)), .silver: try draw(macWheel(.silver))]
        for (build, ring, center) in [(BodyBuild.graphite, DeviceColor.black, DeviceColor.black), (.silver, .silver, .silver),
                                      (.silverBlack, .black, .silver)] {
            let shot = try draw(wheel(build), "\(build.title)-rest")
            let ringShot = try #require(mac[ring]), centerShot = try #require(mac[center])
            #expect(shot.bytes.count == ringShot.bytes.count)
            var ringGap = 0, centerGap = 0
            for y in 0..<shot.height {
                for x in 0..<shot.width {
                    let dx = abs(Double(x) + 0.5 - Double(shot.width) / 2) / Double(Self.scale)
                    let dy = abs(Double(y) + 0.5 - Double(shot.height) / 2) / Double(Self.scale), r = hypot(dx, dy)
                    func gap(_ other: Shot) -> Int {
                        (0..<3).map { abs(Int(shot.bytes[(y * shot.width + x) * 4 + $0]) - Int(other.bytes[(y * shot.width + x) * 4 + $0])) }.max() ?? 0
                    }
                    if r < Self.button - 1 { centerGap = max(centerGap, gap(centerShot)) }
                    // The marks are inside 36 points of the two axes, beyond the button.
                    if r > Self.button + 1.5, min(dx, dy) > 36 || r < Self.button + 8 { ringGap = max(ringGap, gap(ringShot)) }
                }
            }
            #expect(ringGap == 0 && centerGap == 0, "\(build): ring \(ringGap), center \(centerGap) levels from the Mac's")
        }
        #expect(mac[.black]?.bytes != mac[.silver]?.bytes, "the compare sees another wheel")
    }

    /// Pressed: the Mac's darker tones, at the phone's smaller size, and the wheel's color around it.
    @Test func theMetalButtonPressedIsTheMacsAtThePhonesSize() throws {
        for (build, color) in [(BodyBuild.graphite, DeviceColor.black), (.silver, .silver), (.silverBlack, .silver)] {
            let down = try draw(wheel(build, pressed: .center), "\(build.title)-press"), rest = try draw(wheel(build))
            let mac = try draw(macWheel(color, pressed: .center))
            for (x, y) in [(0, 0), (0, -0.9), (0, 0.9), (-0.9, 0), (0.9, 0), (-0.6, -0.6), (0.6, 0.6)] as [(CGFloat, CGFloat)] {
                let r = Self.button, k = r * ClickWheel.Flat.centerScale
                let got = down.at(x * k, y * k, reach: 1), want = mac.at(x * r, y * r, reach: 1), before = rest.at(x * r, y * r, reach: 1)
                #expect(zip(got, want).allSatisfy { abs($0 - $1) <= 1 }, "\(build) \(x) \(y): \(got), want \(want)")
                #expect(zip(got, before).allSatisfy { abs($0 - $1 * 0.94) <= 1.5 }, "\(build) \(x) \(y): \(got), at rest \(before)")
            }
        }
    }

    /// Custom on a metal shell: a light wheel is the Mac's Silver wheel times the color, with its lines;
    /// a dark one is one flat color with the Black wheel's soft shade and no line.
    @Test func aCustomWheelOnMetalIsTheMacsInItsColor() throws {
        let rim = Self.side / 2 - 0.5, out = Self.side * 0.35 / 2.0.squareRoot()
        func shot(_ shell: BodyShell, _ code: UInt32) throws -> Shot {
            let parts = BuildParts.of(.custom, custom: CustomBody(shell: shell, wheel: BodyColor(code: code)))
            return try draw(ClickWheel(
                input: { _ in }, color: .black, catchesScroll: false, wheelSize: Self.side, buttonRadius: Self.button,
                labelSpots: ClickWheel.labelSpots(size: Self.side), flat: .phone(parts: parts), pressAreas: .quarters))
        }
        func part(_ code: UInt32) -> [Double] { [16, 8, 0].map { Double(code >> $0 & 0xff) } }
        let silver = try draw(macWheel(.silver))
        for shell in [BodyShell.graphite, .silver] {
            let white = try shot(shell, 0xffffff), yellow = try shot(shell, 0xf2c94c), blue = try shot(shell, 0x2b62c9)
            for (x, y) in [(-out, -out), (out, -out), (-out, out), (out, out)] {
                #expect(white.at(x, y) == silver.at(x, y), "\(shell) white \(x) \(y)")
                let want = zip(silver.at(x, y), part(0xf2c94c)).map { $0 * $1 / 255 }
                #expect(zip(yellow.at(x, y), want).allSatisfy { abs($0 - $1) <= 1.5 }, "\(shell) \(yellow.at(x, y)), want \(want)")
                #expect(blue.at(x, y) == part(0x2b62c9), "\(shell) \(blue.at(x, y))")
            }
            let side = rim / 2.0.squareRoot(), inside = (rim - 8) / 2.0.squareRoot()
            #expect(yellow.at(side, side)[0] < yellow.at(inside, inside)[0] - 10, "the line at the rim")
            #expect(blue.at(side, side)[0] > blue.at(inside, inside)[0], "no line, a lighter rim")
        }
    }

    /// CLA-445 moved the Mac's ring and center into `BLRing` and `BLCenter`: byte for byte as before,
    /// the drawing kept here as it was.
    @Test func theMacsWheelAndCenterAreAsBefore() throws {
        for black in [true, false] {
            #expect(try draw(BLRing(black: black, size: 225).padding(4)).bytes == draw(OldMacRing(black: black).padding(4)).bytes, "ring, black \(black)")
            for down in [false, true] {
                for tint in [nil, Color(hex: 0x2b62c9)] {
                    let new = try draw(BLCenter(black: black, radius: 40.8, down: down, tint: tint).padding(4))
                    #expect(try new.bytes == draw(OldMacCenter(black: black, down: down, tint: tint).padding(4)).bytes, "center, black \(black), down \(down)")
                }
            }
        }
    }

    private struct OldMacRing: View {
        let black: Bool

        var body: some View {
            Circle()
                .fill(BL.wheel(black: black))
                .overlay { Circle().fill(BL.wheelShade(black: black, radius: 225 / 2)) }
                .overlay { Circle().strokeBorder(Color.black.opacity(BL.wheelInnerRing(black: black)), lineWidth: 1) }
                .background { Circle().fill(Color.black.opacity(BL.wheelRing(black: black))).padding(-0.5) }
                .frame(width: 225, height: 225)
        }
    }

    private struct OldMacCenter: View {
        let black: Bool, down: Bool, tint: Color?

        var body: some View {
            Circle()
                .fill(LinearGradient(stops: BL.center(black: black, down: down), startPoint: .top, endPoint: .bottom))
                .overlay { Circle().fill(BL.centerShade(black: black, radius: 40.8)) }
                .overlay {
                    TopCrescent().fill(Color.black.opacity(BL.centerTopLine(black: black)), style: FillStyle(eoFill: true))
                        .clipShape(Circle())
                }
                .tinted(tint)
                .background { Circle().fill(Color.black.opacity(BL.centerRing(black: black))).padding(-0.5) }
                .frame(width: 81.6, height: 81.6)
        }
    }

    /// The center hint on Hello and the tour's hints: blue on Silver's white wheel, the built cool
    /// white on every other build.
    @Test func theHintsAreBlueOnTheWhiteWheelOnly() throws {
        let menu = try #require(ClickWheel.labelSpots(size: Self.side)[.menu])
        for build in Self.finished {
            let blue = build == .silver
            let glow = try draw(wheel(build, glow: true), "\(build.title)-center-hint")
            let light = glow.at(0, Self.button + 2)
            if blue {  // over white, the cool white light would give at most 50 between blue and red
                #expect(light[2] - light[0] > 60, "\(build) light \(light)")
            } else {
                #expect(light[0] > Double(BuildParts.of(build).wheel.top >> 16) + 20, "\(build) light \(light)")
            }

            let tour = try draw(wheel(build, tour: [.menu]), "\(build.title)-tour-menu")
            var copies = 0, whites = 0
            for y in stride(from: CGFloat(-8), through: 8, by: 1.0 / 3) {
                for x in stride(from: CGFloat(-30), through: 30, by: 1.0 / 3) {
                    let c = tour.at(menu.x - Self.side / 2 + x, menu.y - Self.side / 2 + y)
                    if abs(c[0] - 63) < 14, abs(c[1] - 141) < 14, abs(c[2] - 224) < 14 { copies += 1 }
                    if c.min()! > 240 { whites += 1 }
                }
            }
            #expect(blue ? copies > 200 : copies == 0 && whites > 200, "\(build) MENU: \(copies) blue, \(whites) white pixels")
        }
    }

    /// Invisible's ring and center are today's, byte for byte: the drawing before the builds is
    /// kept here as it was.
    @Test func invisibleDrawsTodaysRingAndCenter() throws {
        let flat = ClickWheel.Flat.phone(parts: .invisible)
        let ring = try draw(FlatRing(flat: flat, size: Self.side)), oldRing = try draw(OldRing())
        #expect(ring.bytes == oldRing.bytes)
        for (down, glow) in [(false, false), (true, false), (false, true), (true, true)] {
            let center = FlatCenter(flat: flat, wheelSize: Self.side, radius: Self.button, down: down, glowFrom: glow ? 0 : nil, centerLight: true)
            let now = try draw(center.padding(50)), old = try draw(OldCenter(down: down, glow: glow).padding(50))
            #expect(now.bytes == old.bytes, "down \(down), light \(glow)")
        }
    }

    /// CLA-445: Invisible Red and Custom on Invisible (a new color, and an old one with its own bottom)
    /// keep the ring and the center from before, byte for byte.
    @Test func theOtherInvisibleBuildsAreAsBefore() throws {
        func custom(_ code: UInt32) -> BuildParts { .of(.custom, custom: CustomBody(wheel: BodyColor(code: code))) }
        let builds: [(BuildParts, UInt32, UInt32, UInt32)] = [
            (.of(.invisibleRed), 0xa11d1a, 0x820d0e, 0xf3e4e2), (custom(0xffffff), 0xffffff, 0xdbdbdb, 0x424242),
            (custom(0x338033), 0x338033, 0x2c6e2c, 0xd2e3d2), (custom(0x363b4f), 0x363b4f, 0x2e3345, 0xa3a9bb),
        ]
        for (parts, top, bottom, marks) in builds {
            let flat = ClickWheel.Flat.phone(parts: parts), name = String(top, radix: 16)
            #expect(flat.label == Color(hex: marks) && flat.centerPart == .built && parts.shell == .black && parts.border == .built, "\(name)")
            #expect(try draw(FlatRing(flat: flat, size: Self.side)).bytes == draw(OldRing(colors: [Color(hex: top), Color(hex: bottom)])).bytes, "\(name)")
            for down in [false, true] {
                let center = FlatCenter(flat: flat, wheelSize: Self.side, radius: Self.button, down: down, glowFrom: nil, centerLight: true)
                #expect(try draw(center.padding(50)).bytes == draw(OldCenter(down: down, glow: false).padding(50)).bytes, "\(name), down \(down)")
            }
        }
    }

    private struct OldRing: View {
        var colors = ClickWheel.Flat.phone.ring

        var body: some View {
            Circle().fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                .overlay { Circle().strokeBorder(ClickWheel.Flat.ringEdge, lineWidth: 1) }
                .frame(width: BuildWheelTests.side, height: BuildWheelTests.side)
        }
    }

    private struct OldCenter: View {
        let down: Bool, glow: Bool

        var body: some View {
            let radius = BuildWheelTests.button, u = BuildWheelTests.side / ClickWheel.Flat.mockWheel
            Circle()
                .fill(LinearGradient(colors: down ? ClickWheel.Flat.centerDown : ClickWheel.Flat.phone.center, startPoint: .top, endPoint: .bottom)
                    .shadow(.inner(color: .black.opacity(down ? 0.9 : 0.8), radius: down ? 3.5 * u : 2, y: down ? 3 * u : 1)))
                .overlay { if glow { CenterWrap(from: 0, radius: radius) } }
                .scaleEffect(down ? ClickWheel.Flat.centerScale : 1)
                .frame(width: radius * 2, height: radius * 2)
                .background { if glow { CenterLight(from: 0, radius: radius) } }
        }
    }
}
