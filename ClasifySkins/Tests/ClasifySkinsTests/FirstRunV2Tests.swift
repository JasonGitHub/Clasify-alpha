import AppKit
import ClasifyCore
import CoreGraphics
import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// iPhone first run version 2 (Jason's build OK 12:58 JST 12-18; spec
/// `first-run-v2-build-spec.md`): the glow rule, the opening line, the joined h and e and the
/// "one slow move" camera.
@Suite struct FirstRunV2MathTests {
    func close(_ a: CGFloat, _ b: CGFloat, _ e: CGFloat = 0.001) -> Bool { abs(a - b) < e }

    /// The h runs into the e with no corner: one segment of the shared path changed (iPhone and
    /// Mac, Jason 13:05 JST 12-18); the rest of the word is as before.
    @Test func theHRunsIntoTheE() {
        #expect(Hello.pathData.contains("C86 99 98 90 108 80 C116 72 121 64 115 60 C107 55 98 64 98 78"))
        #expect(!Hello.pathData.contains("C84 98 92 88 96 80"))
        #expect(Hello.curves.curves.count == 22 && Hello.curves.curves.last?.2 == CGPoint(x: 282, y: 62))
        // No corner where the h's foot (78 95) meets the new segment: the tangents line up.
        let c = Hello.curves.curves
        let foot = c[4], next = c[5]
        let into = CGPoint(x: foot.2.x - foot.1.x, y: foot.2.y - foot.1.y), out = CGPoint(x: next.0.x - foot.2.x, y: next.0.y - foot.2.y)
        let cross = into.x * out.y - into.y * out.x, dot = into.x * out.x + into.y * out.y
        #expect(dot > 0 && abs(atan2(cross, dot)) < 0.12)
    }

    /// "One slow move": close (1.86) and left (x 126) at the start, at rest (1.24 around the
    /// middle) from 4.0 s; it never follows the pen.
    @Test func theCameraMakesOneSlowMove() {
        let h: CGFloat = 284.5
        let start = FirstHello.camera(at: 0, screenHeight: h)
        #expect(close(start.scale, 1.24 * 1.5))
        // The screen's middle shows the point (126, CAMY).
        #expect(close(150 - start.offset.width, start.scale * 126, 0.01))
        #expect(close(142.25 - start.offset.height, start.scale * FirstHello.camY(screenHeight: h), 0.01))
        for t in [4.0, 6, 30] {
            let c = FirstHello.camera(at: t, screenHeight: h)
            #expect(close(c.scale, 1.24) && close(c.offset.width, 150 - 150 * 1.24) && close(c.offset.height, 142.25 - 142.25 * 1.24))
        }
        // Smooth: no frame jumps (60 fps), the zoom only goes down.
        var last = FirstHello.camera(at: 0, screenHeight: h)
        for i in 1...300 {
            let c = FirstHello.camera(at: Double(i) / 60, screenHeight: h)
            #expect(c.scale <= last.scale + 1e-9)
            #expect(abs(c.offset.width - last.offset.width) < 1.5 && abs(c.offset.height - last.offset.height) < 1.5)
            last = c
        }
    }

    /// The written word stays inside the screen in every frame (60 fps), with the crisp line's
    /// half width, on the Pro Max and the SE.
    @Test func theWordStaysInsideTheScreenInEveryFrame() {
        for h in [PocketMeasures.phone.screenHeight, 225] {
            let o = FirstHello.wordOrigin(screenHeight: h), u = CGFloat(Hello.unit), points = FirstHello.even
            var least = CGFloat.infinity
            for i in 0...300 {
                let t = Double(i) / 60, c = FirstHello.camera(at: t, screenHeight: h)
                let written = Int(FirstHello.written(at: t) * Double(points.count - 1))
                let half = 5.5 * u * c.scale
                for p in points[0...written] {
                    let x = c.offset.width + c.scale * (o.x + p.x * u), y = c.offset.height + c.scale * (o.y + p.y * u)
                    least = min(least, x - half, Pocket.screenWidth - x - half, y - half, h - y - half)
                }
            }
            #expect(least > 0, "screen height \(h): the word leaves the screen by \(-least)")
        }
    }
}

/// The glow rule, in a real window on black and on the light screen (CI's window is 1x), and
/// at 2x with `ImageRenderer`: straight lines with each glow's values, measured across.
@MainActor @Suite struct FirstRunV2GlowTests {
    /// A glow: width and blur in points, opacity, and its tail rule.
    struct Glow {
        let name: String, width: CGFloat, blur: CGFloat, opacity: Double, fit: SoftGlow.Fit
    }

    /// The Pro Max's hello scale: path units in points (2/3) x the camera at rest (1.24) x the
    /// LCD's scale (1.304).
    static let hello: CGFloat = 2.0 / 3.0 * 1.24 * 1.304
    static let glows = [
        Glow(name: "opening wide", width: 26, blur: 12, opacity: 0.4, fit: OpeningLine.wideFit),
        Glow(name: "opening mid", width: 10, blur: 3.5, opacity: 0.75, fit: OpeningLine.midFit),
        Glow(name: "hello glow", width: 13 * hello, blur: 3.2 * hello, opacity: 0.5, fit: FirstHelloWord.glowFit),
        Glow(name: "hello shade", width: 11 * hello, blur: 3.2 * hello, opacity: 0.16, fit: FirstHelloWord.shadeFit),
        Glow(name: "hello color glow", width: 14 * hello, blur: 1.6 * hello, opacity: 0.45, fit: .plain),
    ]
    /// The hello's blue (`PocketHello.nano[1]`) and the light screen.
    static let blue = (r: 45.0, g: 139.0, b: 224.0), light = (r: 223.0, g: 230.0, b: 238.0)
    static let size = CGSize(width: 240, height: 200)
    static let strokeColor = Color(red: blue.r / 255, green: blue.g / 255, blue: blue.b / 255)

    func scene(_ glow: Glow, ground: Color, way: Way) -> some View {
        ZStack(alignment: .topLeading) {
            ground
            Self.strokeColor.frame(width: 12, height: 12)  // the reference for the peak
            switch way {
            case .soft:
                SwiftUI.Canvas { context, size in
                    let line = Path { p in
                        p.move(to: CGPoint(x: 20, y: size.height / 2))
                        p.addLine(to: CGPoint(x: size.width - 20, y: size.height / 2))
                    }
                    SoftGlow.stroke(&context, line, with: .color(Self.strokeColor),
                                    width: glow.width, blur: glow.blur, opacity: glow.opacity, fit: glow.fit, cap: .butt)
                }
            case .built:  // build 126's way: a shape view with `.blur`
                Path { p in
                    p.move(to: CGPoint(x: 20, y: Self.size.height / 2))
                    p.addLine(to: CGPoint(x: Self.size.width - 20, y: Self.size.height / 2))
                }
                .stroke(Self.strokeColor, style: StrokeStyle(lineWidth: glow.width))
                .blur(radius: glow.blur)
                .opacity(glow.opacity)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    enum Way { case soft, built }

    /// The picture's RGBA bytes, in sRGB, top row first.
    func rgba(_ image: CGImage) -> [UInt8] {
        let w = image.width, h = image.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return [] }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: w * h * 4))
    }

    /// One column across the line (the mean of 41 columns at the middle), per channel, top first.
    func profile(_ image: CGImage) -> [(r: Double, g: Double, b: Double)] {
        let w = image.width, h = image.height, bytes = rgba(image)
        let span = 20 * w / Int(Self.size.width)
        return (0..<h).map { y in
            var r = 0.0, g = 0.0, b = 0.0
            for x in (w / 2 - span)...(w / 2 + span) {
                let i = (y * w + x) * 4
                r += Double(bytes[i]); g += Double(bytes[i + 1]); b += Double(bytes[i + 2])
            }
            let n = Double(2 * span + 1)
            return (r / n, g / n, b / n)
        }
    }

    /// The solid blue in the scene's top left corner, as drawn (the reference for the peak).
    func solid(_ image: CGImage) -> (r: Double, g: Double, b: Double) {
        let bytes = rgba(image), i = (4 * image.width + 4) * 4
        return (Double(bytes[i]), Double(bytes[i + 1]), Double(bytes[i + 2]))
    }

    /// The largest jump off a straight line between neighbours (|v - (left + right) / 2|), in
    /// levels, outside the stroke, above what the mock's own smooth curve has there (`curve`, in
    /// levels, top row first): a hard end of the tail shows here; the smooth fall does not. A
    /// narrow glow at 1x bends by more than a level near its edge by itself.
    func step(_ v: [Double], from: Int, curve: [Double]) -> Double {
        var most = 0.0
        for i in 1..<(v.count - 1) where abs(i - v.count / 2) > from {
            let own = abs(curve[i] - (curve[i - 1] + curve[i + 1]) / 2)
            most = max(most, abs(v[i] - (v[i - 1] + v[i + 1]) / 2) - own)
        }
        return most
    }

    /// The mock's glow across the line at `scale`, in levels, with `top` at the middle row (the
    /// blur of the stroke, as `feGaussianBlur`, then the glow's own tail cut), top row first.
    /// Each pixel's mean over its height. The cut bends the tail where it ends (no jump in value),
    /// so the curve carries it too: a step is only what is not in the designed shape.
    func curve(_ glow: Glow, scale: Int, rows: Int, top: Double) -> [Double] {
        let w = Double(glow.width) * glow.fit.width, s = Double(glow.blur)
        func f(_ d: Double) -> Double { 0.5 * (erf((d + w / 2) / (s * 2.squareRoot())) - erf((d - w / 2) / (s * 2.squareRoot()))) }
        func pixel(_ i: Int) -> Double {
            let d = (Double(i - rows / 2)) / Double(scale)
            var sum = 0.0
            for k in 0..<8 { sum += SoftGlow.tail(f(d + (Double(k) + 0.5) / 8 / Double(scale)), cut: glow.fit.cut) }
            return sum / 8
        }
        let peak = pixel(rows / 2)
        return (0..<rows).map { top * pixel($0) / peak }
    }

    func shots(_ view: some View) throws -> [(scale: Int, image: CGImage)] {
        let window = try #require(CoverEdgeTests.shown(view, size: Self.size))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return [(window.width / Int(Self.size.width), window), (2, try #require(renderer.cgImage))]
    }

    /// The red test: on black, the tail of every glow has no step above 1 level and ends at 0.
    /// The built way is measured beside it (log line), to show the fault it had.
    @Test func everyGlowEndsInATailWithNoStep() throws {
        for glow in Self.glows {
            for (scale, image) in try shots(scene(glow, ground: .black, way: .soft)) {
                let p = profile(image), lum = p.map { 0.299 * $0.r + 0.587 * $0.g + 0.114 * $0.b }
                let edge = Int((glow.width / 2 + 1) * CGFloat(scale))
                let jump = step(lum, from: edge, curve: curve(glow, scale: scale, rows: lum.count, top: lum[lum.count / 2]))
                #expect(jump <= 1, "\(glow.name) @\(scale)x: a step of \(jump) levels in its tail")
                #expect(lum[2] < 1 && lum[lum.count - 3] < 1, "\(glow.name) @\(scale)x: the tail does not reach 0 in the window")
                print("first run v2 glow: \(glow.name) @\(scale)x soft: largest step \(String(format: "%.2f", jump)), peak \(String(format: "%.1f", lum.max() ?? 0))")
            }
            for (scale, image) in try shots(scene(glow, ground: .black, way: .built)) {
                let p = profile(image), lum = p.map { 0.299 * $0.r + 0.587 * $0.g + 0.114 * $0.b }
                let jump = step(lum, from: Int((glow.width / 2 + 1) * CGFloat(scale)),
                                curve: curve(glow, scale: scale, rows: lum.count, top: lum[lum.count / 2]))
                print("first run v2 glow: \(glow.name) @\(scale)x built .blur: largest step \(String(format: "%.2f", jump))")
            }
        }
    }

    /// The tail keeps the stroke's hue: on black every tail pixel is the stroke's blue, darker
    /// (no white or tinted fringe); on the light screen no channel goes above the screen's.
    @Test func theTailKeepsTheStrokesHue() throws {
        for glow in Self.glows {
            for (scale, image) in try shots(scene(glow, ground: .black, way: .soft)) {
                let p = profile(image), top = p[p.count / 2]
                for (y, c) in p.enumerated() where c.b > 12 {
                    #expect(abs(c.r / c.b - top.r / top.b) <= 0.06 && abs(c.g / c.b - top.g / top.b) <= 0.06,
                            "\(glow.name) @\(scale)x row \(y) on black: \(c), not the hue of the line's middle \(top)")
                }
            }
            let ground = Color(red: Self.light.r / 255, green: Self.light.g / 255, blue: Self.light.b / 255)
            for (scale, image) in try shots(scene(glow, ground: ground, way: .soft)) {
                for (y, c) in profile(image).enumerated() {
                    #expect(c.r <= Self.light.r + 1 && c.g <= Self.light.g + 1 && c.b <= Self.light.b + 1,
                            "\(glow.name) @\(scale)x row \(y) on the light screen: \(c), a bright fringe")
                }
            }
        }
    }

    /// The glow keeps the mock's layer: its peak and its half-height width within 3 % of the
    /// mock's (an SVG `feGaussianBlur` with stdDeviation = blur of the stroke, times opacity).
    @Test func theGlowKeepsTheMocksPeakAndWidth() throws {
        func phi(_ x: Double) -> Double { 0.5 * (1 + erf(x / 2.squareRoot())) }
        for glow in Self.glows {
            let w = Double(glow.width), s = Double(glow.blur)
            func mock(_ d: Double) -> Double { glow.opacity * (phi((d + w / 2) / s) - phi((d - w / 2) / s)) }
            let peak = mock(0)
            var half = 0.0
            while mock(half) > peak / 2 { half += 0.01 }
            for (scale, image) in try shots(scene(glow, ground: .black, way: .soft)) {
                let full = solid(image).b
                let blue = profile(image).map { $0.b / full }
                let top = blue.max() ?? 0
                let above = blue.filter { $0 > top / 2 }.count
                let width = Double(above) / Double(scale)
                // 3 %, plus 1.5 levels: the reading's own precision in 8 bits (rounding, sRGB read back).
                #expect(abs(top - peak) <= 0.03 * peak + 1.5 / full, "\(glow.name) @\(scale)x: peak \(top) vs the mock's \(peak)")
                #expect(abs(width - 2 * half) <= 0.03 * 2 * half + 1 / Double(scale),
                        "\(glow.name) @\(scale)x: half-height width \(width) vs the mock's \(2 * half)")
                print("first run v2 glow: \(glow.name) @\(scale)x peak \(String(format: "%.3f", top)) (mock \(String(format: "%.3f", peak))), half-height width \(String(format: "%.2f", width)) (mock \(String(format: "%.2f", 2 * half)))")
            }
        }
    }

    /// The wide glow at 4x contrast: no bands (every row within 1 level of the smooth fall,
    /// 4 levels at 4x). The glow has no added noise; this shows whether it needs it.
    @Test func theWideGlowShowsNoBandsAt4xContrast() throws {
        let glow = Self.glows[0]
        for (scale, image) in try shots(scene(glow, ground: .black, way: .soft)) {
            let blue = profile(image).map(\.b)
            let jump = step(blue, from: Int((glow.width / 2 + 1) * CGFloat(scale)),
                            curve: curve(glow, scale: scale, rows: blue.count, top: blue[blue.count / 2]))
            #expect(jump * 4 <= 4, "\(glow.name) @\(scale)x: a band of \(jump * 4) levels at 4x contrast")
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
                // The picture at 4x contrast, for the MATCH.
                let w = image.width, h = image.height
                var bytes = rgba(image)
                for k in 0..<(w * h) { for c in 0..<3 { bytes[k * 4 + c] = UInt8(min(255, Int(bytes[k * 4 + c]) * 4)) } }
                if let provider = CGDataProvider(data: Data(bytes) as CFData),
                   let boosted = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                         provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
                   let png = NSBitmapImageRep(cgImage: boosted).representation(using: .png, properties: [:]) {
                    try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("first-run-v2-wide-glow-4x-contrast@\(scale)x.png"))
                }
            }
        }
    }
}

/// The pictures for Designer 2's MATCH (spec "MATCH" list), with `SNAPSHOT_DIR`: the Pro Max
/// at 1x and 3x (opening at 3 moments, hello at 4 moments and finished), and the Mac's hello
/// with the joined h and e at 1x and 2x (each look written).
@MainActor @Suite struct FirstRunV2PictureTests {
    @Test func thePhonesOpeningAndHello() throws {
        try AppState.$firstRunFadeOn.withValue(true) {
            let shots = FirstHelloSnapshotTests()
            let s = shots.hello()
            for scale in [1, 3] {
                for t in [0.6, 1.0, 1.5] { _ = try shots.render(s, at: 100 + t, scale: scale, "v2-opening-\(t)s") }
                for t in [0.6, 1.2, 1.8, 2.4] {
                    _ = try shots.render(s, at: 100 + FirstHello.opening + t, scale: scale, "v2-hello-\(t)s")
                }
                _ = try shots.render(s, at: 100 + FirstHello.opening + 4.5, scale: scale, "v2-hello-finished")
            }
        }
    }

    @Test func theMacsHelloWithTheJoinedHAndE() throws {
        var s = AppState.silver
        s.stack = [Frame(screen: .hello)]
        for scale in [1, 2] {
            for (look, time) in [("t2-ink", 2.4), ("t3-blue", 5.4), ("t4-rainbow", 8.4), ("t5-glass", 12.5)] {
                let skin = PocketSkin(state: s, interactive: false).environment(\.animationTime, time)
                let renderer = ImageRenderer(content: skin)
                renderer.scale = CGFloat(scale)
                let image = try #require(renderer.cgImage)
                if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
                   let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                    try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("v2-mac-hello-\(look)@\(scale)x.png"))
                }
            }
        }
    }
}
