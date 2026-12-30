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

    /// "One slow move": close (1.86) and left (x 126) at the start, at rest (1.24 around the
    /// middle) from 4.0 s; it never follows the pen.

    /// The written word stays inside the screen in every frame (60 fps), with the crisp line's
    /// half width, on the Pro Max and the SE.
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

    /// The tail keeps the stroke's hue: on black every tail pixel is the stroke's blue, darker
    /// (no white or tinted fringe); on the light screen no channel goes above the screen's.

    /// The glow keeps the mock's layer: its peak and its half-height width within 3 % of the
    /// mock's (an SVG `feGaussianBlur` with stdDeviation = blur of the stroke, times opacity).

    /// The wide glow at 4x contrast: no bands (every row within 1 level of the smooth fall,
    /// 4 levels at 4x). The glow has no added noise; this shows whether it needs it.
}

/// The pictures for Designer 2's MATCH (spec "MATCH" list), with `SNAPSHOT_DIR`: the Pro Max
/// at 1x and 3x (opening at 3 moments, hello at 4 moments and finished), and the Mac's hello
/// with the joined h and e at 1x and 2x (each look written).
@MainActor @Suite struct FirstRunV2PictureTests {

}
