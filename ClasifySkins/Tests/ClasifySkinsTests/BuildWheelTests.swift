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

    /// The four points `r` out from the middle.
    static func sides(_ r: CGFloat) -> [(CGFloat, CGFloat)] { [(0, -r), (0, r), (-r, 0), (r, 0)] }

    func near(_ a: [Double], _ b: Double, _ e: Double = 3) -> Bool { a.allSatisfy { abs($0 - b) <= e } }

    /// The spec's table and formula: first and last tone along (y + 0.25 x) / 1.03 from the
    /// button's middle; pressed x 0.90.
    @Test func theMetalButtonHasTheSpecsTones() {
        let graphite = ClickWheel.Flat.Metal.graphite, silver = ClickWheel.Flat.Metal.silver
        #expect(graphite.first == 51 && graphite.last == 41 && silver.first == 226 && silver.last == 190)
        #expect(silver.tone(x: 0, y: 0) == 208 && graphite.tone(x: 0, y: 0) == 46)
        #expect(abs(silver.tone(x: 0, y: -1) - (226 - 36 * (1 - 1 / 1.03) / 2)) < 0.001)
        #expect(silver.tone(x: -0.7, y: -0.7) > silver.tone(x: 0.7, y: -0.7), "the light comes from the top left")
        #expect(abs(silver.pressed.tone(x: 0.3, y: 0.5) - silver.tone(x: 0.3, y: 0.5) * 0.9) < 0.001)
    }

    @Test func eachBuildsWheelReadsItsParts() {
        let flats = Self.finished.map { ClickWheel.Flat.phone(parts: .of($0)) }
        #expect(flats.map(\.flush) == [false, false, true, true, true])
        #expect(flats.map(\.metal) == [nil, nil, .graphite, .silver, .silver])
        #expect(flats.map(\.hint) == [.white, .white, .white, .blue, .white], "only the white wheel has blue hints")
        for color in WheelColor.allCases {  // today's wheels keep today's drawing
            let flat = ClickWheel.Flat.phone(color: color)
            #expect(!flat.flush && flat.metal == nil && flat.hint == .white && flat.spots == 1, "\(color)")
        }
        #expect(flats.map(\.spots) == [1, 1, 1, 0.32, 1])
        // The two sides of luminance 0.6: grey 202 is 0.599, grey 203 is 0.606.
        #expect(!ClickWheel.Flat.isLight(0xcacaca) && ClickWheel.Flat.isLight(0xcbcbcb))
        #expect(!ClickWheel.Flat.isLight(0xbabec1), "today's Silver wheel is not light")
        var parts = BuildParts.of(.silver)
        parts.wheel = .init(top: 0xcacaca, bottom: 0xcacaca, flush: true)
        #expect(ClickWheel.Flat.phone(parts: parts).spots == 1 && ClickWheel.Flat.phone(parts: parts).hint == .white)
        parts.wheel = .init(top: 0xcbcbcb, bottom: 0xcbcbcb, flush: true)
        #expect(ClickWheel.Flat.phone(parts: parts).spots == 0.32 && ClickWheel.Flat.phone(parts: parts).hint == .blue)
    }

    /// The dark spot under a press and a turn is x 0.32 on the white wheel: 13 and 14 % black at
    /// its middle, not 40 and 45 %. On a black wheel it is as built.
    @Test func thePressSpotIsWeakerOnTheWhiteWheel() throws {
        let out = Self.side * 0.36, finger = CGPoint(x: Self.side / 2 + out, y: Self.side / 2)
        for (name, lean, share) in [("press-next", ClickWheel.Lean.press(at: finger, size: Self.side), 0.40),
                                    ("turn", ClickWheel.Lean.turn(at: finger, size: Self.side), 0.45)] {
            func darkest(_ build: BodyBuild) throws -> Double {
                let shot = try draw(wheel(build, lean: lean), "\(build.rawValue)-\(name)")
                let row = stride(from: Self.button + 4, through: Self.side / 2 - 8, by: 1).map { shot.at($0, 30)[0] }
                return row.min() ?? -1
            }
            // 30 points beside the spot's middle, clear of the Next mark: a little under full strength.
            let white = try darkest(.silver) / 255, black = try darkest(.silverBlack) / 19
            #expect(white > 1 - share * 0.32 - 0.02 && white < 0.95, "\(name) white \(white)")
            #expect(black < 1 - share * 0.6, "\(name) black \(black)")
        }
    }

    /// Flush: no line, shadow or bright edge at the wheel's and the button's rim.
    @Test func theMetalBuildsHaveNoLineAtAnyRim() throws {
        let rim = Self.side / 2 - 0.5
        for build in Self.flush {
            let shot = try draw(wheel(build), "\(build.rawValue)-rest"), parts = BuildParts.of(build)
            let ring = Double(parts.wheel.top & 0xff)
            for (x, y) in Self.sides(rim) { #expect(near(shot.at(x, y), ring), "\(build) rim \(shot.at(x, y))") }
            for out in [Self.button + 1, Self.button + 3, Self.button + 8] {
                for (x, y) in Self.sides(out) { #expect(near(shot.at(x, y), ring), "\(build) beside the button \(shot.at(x, y))") }
            }
        }
        // The same places on Invisible hold today's edge line, so the check can see one.
        let today = try draw(wheel(.invisible))
        #expect(today.at(0, -rim)[0] > 0x24 + 8 && today.at(0, rim)[0] < 0x18 - 8, "\(today.at(0, -rim)) \(today.at(0, rim))")
    }

    /// The button at rest, and pressed: smaller, every tone x 0.90, no darker top (the inner
    /// shadow of today's press).
    @Test func theMetalButtonIsDrawnAtRestAndPressed() throws {
        let spots: [(CGFloat, CGFloat)] = [(0, 0), (0, -0.94), (0, 0.94), (-0.94, 0), (0.94, 0), (-0.6, -0.6), (0.6, 0.6)]
        for build in Self.flush {
            let metal = try #require(ClickWheel.Flat.phone(parts: .of(build)).metal)
            let rest = try draw(wheel(build)), down = try draw(wheel(build, pressed: .center), "\(build.rawValue)-press")
            for (x, y) in spots {
                let r = Self.button, tone = metal.tone(x: x, y: y), at = rest.at(x * r, y * r, reach: 2)
                #expect(near(at, tone), "\(build) at rest \(x) \(y): \(at), want \(tone)")
                let k = r * ClickWheel.Flat.centerScale, pressed = down.at(x * k, y * k, reach: 2)
                #expect(near(pressed, tone * 0.9), "\(build) pressed \(x) \(y): \(pressed), want \(tone * 0.9)")
            }
            let edge = Self.button - 0.7  // inside the button at rest, outside the smaller one
            #expect(near(down.at(0, edge), Double(BuildParts.of(build).wheel.top & 0xff)), "\(build) \(down.at(0, edge))")
        }
    }

    /// The center hint on Hello and the tour's hints: blue on Silver's white wheel, the built cool
    /// white on every other build.
    @Test func theHintsAreBlueOnTheWhiteWheelOnly() throws {
        let menu = try #require(ClickWheel.labelSpots(size: Self.side)[.menu])
        for build in Self.finished {
            let blue = build == .silver
            let glow = try draw(wheel(build, glow: true), "\(build.rawValue)-center-hint")
            let light = glow.at(0, Self.button + 2)
            if blue {  // over white, the cool white light would give at most 50 between blue and red
                #expect(light[2] - light[0] > 60, "\(build) light \(light)")
            } else {
                #expect(light[0] > Double(BuildParts.of(build).wheel.top >> 16) + 20, "\(build) light \(light)")
            }

            let tour = try draw(wheel(build, tour: [.menu]), "\(build.rawValue)-tour-menu")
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

    private struct OldRing: View {
        var body: some View {
            Circle().fill(LinearGradient(colors: ClickWheel.Flat.phone.ring, startPoint: .top, endPoint: .bottom))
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
