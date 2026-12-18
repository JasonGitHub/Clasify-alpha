import CoreGraphics
import Foundation
import SwiftUI

/// iPhone first run version 2 (Jason's build OK 12:58 JST 12-18; spec `first-run-v2-build-spec.md`,
/// "Rules for every glow and soft edge"). One helper for every glow of the first run:
/// - a glow is one smooth curve that ends at 0, with no hard end (Jason saw a rectangle cut the
///   opening line's glow: the blur stops at a level above 0);
/// - plus fine noise of about +-0.9 of an 8-bit level, so dim glows show no rings;
/// - a glow is drawn once at a fixed size and blur; only its opacity (or a scale) moves.
enum SoftGlow {
    /// The fine noise, in 8-bit levels (the spec's +-0.9).
    static let noise = 0.9

    /// Where a device blur was seen to stop, as a share of the glow's peak: Jason's screenshot
    /// of build 126 (IMG_4994), the opening glow's tail ends 2 to 4 levels above 0 beside a peak
    /// of 46 (2.3 / 46 rounded up). The cut of the wide glows' tail rule.
    static let deviceShare = 0.05

    /// A pixel's noise, -1...1, from its place: a fixed hash, so a pixel keeps its noise from
    /// frame to frame and the glow does not shimmer.
    static func dither(_ x: Int, _ y: Int) -> Double {
        var h = UInt32(truncatingIfNeeded: (x &* 73_856_093) ^ (y &* 19_349_663))
        h ^= h >> 13
        h = h &* 0x5bd1_e995
        h ^= h >> 15
        return Double(h & 0xffff) / 32_767.5 - 1
    }

    /// An 8-bit level for a value 0...1, with the noise. 0 stays 0, so the tail ends at 0.
    static func level(_ v: Double, x: Int, y: Int) -> UInt8 {
        guard v > 0 else { return 0 }
        return UInt8(min(255, max(0, (v * 255 + noise * dither(x, y)).rounded())))
    }

    /// The tail rule for a blurred layer whose blur stops at `cut` (a part of its peak, 0...1):
    /// alpha a becomes max(0, (a - cut) / (1 - cut)). It is 0 at the cut and grows from there
    /// with no step, so the glow reaches 0 before the blur stops.
    static func tail(_ a: Double, cut: Double) -> Double {
        guard cut > 0 else { return a }
        return max(0, (a - cut) / (1 - cut))
    }

    /// The color matrix of `tail`: colors as they are, alpha remapped.
    static func tailMatrix(cut: Double) -> ColorMatrix {
        var m = ColorMatrix()
        guard cut > 0 else { return m }
        m.a4 = Float(1 / (1 - cut))
        m.a5 = Float(-cut / (1 - cut))
        return m
    }

    /// A blurred stroke's fit to the tail rule: its cut, as a share of the glow's own peak, and
    /// the width and opacity that give back the mock's peak and half-height width after the
    /// cut. The mock's glow is a Gaussian blur (deviation `blur`) of a stroke `width` wide; the
    /// fit only depends on width / blur, so it is the same at every scale.
    struct Fit: Sendable {
        /// The cut in the layer's alpha (the share times the glow's peak alpha).
        let cut: Double
        /// The stroke's width and the layer's opacity, as factors.
        let width: Double, opacity: Double

        /// No cut: the glow as the mock draws it.
        static let plain = Fit(cut: 0, width: 1, opacity: 1)

        init(cut: Double, width: Double, opacity: Double) {
            self.cut = cut; self.width = width; self.opacity = opacity
        }

        init(width w: Double, blur s: Double, share: Double) {
            guard share > 0, s > 0 else { self = .plain; return }
            func profile(_ w: Double) -> (Double) -> Double {
                { d in 0.5 * (erf((d + w / 2) / (s * 2.squareRoot())) - erf((d - w / 2) / (s * 2.squareRoot()))) }
            }
            func half(_ f: (Double) -> Double) -> Double {
                let top = f(0)
                var lo = 0.0, hi = w + 10 * s
                for _ in 0..<50 { let m = (lo + hi) / 2; if f(m) > top / 2 { lo = m } else { hi = m } }
                return lo
            }
            let mock = profile(w), peak = mock(0), target = half(mock), cut = share * peak
            var lo = w, hi = 2 * w
            for _ in 0..<40 {
                let m = (lo + hi) / 2, wide = profile(m)
                if half({ SoftGlow.tail(wide($0), cut: cut) }) < target { lo = m } else { hi = m }
            }
            let cutPeak = SoftGlow.tail(profile(lo)(0), cut: cut)
            self.init(cut: cut, width: lo / w, opacity: cutPeak > 0 ? peak / cutPeak : 1)
        }
    }

    /// A blurred stroke in a Canvas, as one glow: blur `blur` (points), then the tail rule with
    /// `fit`'s cut, then `opacity`. The blur's layer is the whole canvas, so nothing trims it at
    /// the stroke's bounds. `fit` widens the stroke and lifts the opacity so the peak and the
    /// half-height width stay the mock's.
    static func stroke(_ context: inout GraphicsContext, _ path: Path, with shading: GraphicsContext.Shading,
                       width: CGFloat, blur: CGFloat, opacity: Double, fit: Fit = .plain, cap: CGLineCap = .round) {
        guard opacity > 0 else { return }
        context.drawLayer { outer in
            outer.opacity = min(1, opacity * fit.opacity)
            outer.addFilter(.colorMatrix(tailMatrix(cut: fit.cut)))
            outer.drawLayer { inner in
                inner.addFilter(.blur(radius: blur))
                inner.stroke(path, with: shading, style: StrokeStyle(lineWidth: width * CGFloat(fit.width), lineCap: cap, lineJoin: .round))
            }
        }
    }

    /// A round light, drawn once on the CPU: `alpha(r)` for r in points from the centre, 0...1,
    /// in one color (`red`, `green`, `blue` 0...1), out to `radius` points, at `scale` pixels a
    /// point. Premultiplied, with the noise; every pixel where alpha is 0 is 0.
    /// Show it with `Image(decorative:scale:)` at `2 x radius` points; move only its opacity or scale.
    static func radial(radius: CGFloat, scale: CGFloat, red: Double, green: Double, blue: Double,
                       alpha: (Double) -> Double) -> CGImage? {
        let side = max(1, Int((2 * radius * scale).rounded(.up)))
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let mid = Double(side) / 2
        for y in 0..<side {
            for x in 0..<side {
                let dx = (Double(x) + 0.5 - mid) / Double(scale), dy = (Double(y) + 0.5 - mid) / Double(scale)
                let a = min(max(alpha((dx * dx + dy * dy).squareRoot()), 0), 1)
                guard a > 0 else { continue }
                let i = (y * side + x) * 4
                let la = level(a, x: x, y: y)
                guard la > 0 else { continue }
                bytes[i] = min(la, level(red * a, x: x, y: y))
                bytes[i + 1] = min(la, level(green * a, x: x, y: y))
                bytes[i + 2] = min(la, level(blue * a, x: x, y: y))
                bytes[i + 3] = la
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
