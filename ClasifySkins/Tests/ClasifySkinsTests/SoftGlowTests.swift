import CoreGraphics
import Foundation
import Testing

@testable import ClasifySkins

/// First run version 2: the glow rules (spec "Rules for every glow and soft edge").
@Suite struct SoftGlowTests {
    @Test func theTailReachesZeroAtTheCutWithNoStep() {
        for cut in [0.004, 0.02, 0.05, 0.12] {
            #expect(SoftGlow.tail(cut, cut: cut) == 0)
            #expect(SoftGlow.tail(cut / 2, cut: cut) == 0)
            #expect(SoftGlow.tail(1, cut: cut) == 1)
            // Continuous: a small change in alpha gives a small change after the rule.
            var last = 0.0
            for i in 0...10_000 {
                let a = Double(i) / 10_000, v = SoftGlow.tail(a, cut: cut)
                #expect(v >= last && v - last <= 1.0 / 10_000 / (1 - cut) + 1e-12)
                last = v
            }
        }
        #expect(SoftGlow.tail(0.3, cut: 0) == 0.3)
    }

    @Test func theMatrixIsTheTailRule() {
        let cut = 0.05, m = SoftGlow.tailMatrix(cut: cut)
        for a in [0.0, 0.05, 0.2, 0.7, 1] {
            let v = max(0, Double(m.a4) * a + Double(m.a5))
            #expect(abs(v - SoftGlow.tail(a, cut: cut)) < 1e-6)
        }
        #expect(m.r1 == 1 && m.g2 == 1 && m.b3 == 1)
    }

    /// The fit keeps the mock's glow: after the cut, the peak and the half-height width are the
    /// uncut glow's, and the tail reaches 0 where the uncut glow is still at the cut.
    @Test func theFitKeepsTheMocksPeakAndWidth() {
        func profile(_ w: Double, _ s: Double) -> (Double) -> Double {
            { d in 0.5 * (erf((d + w / 2) / (s * 2.squareRoot())) - erf((d - w / 2) / (s * 2.squareRoot()))) }
        }
        func half(_ f: (Double) -> Double) -> Double {
            let top = f(0)
            var d = 0.0
            while f(d) > top / 2 { d += 0.001 }
            return d
        }
        for (w, s) in [(26.0, 12.0), (10, 3.5), (13, 3.2), (11, 3.2)] {
            let fit = SoftGlow.Fit(width: w, blur: s, share: SoftGlow.deviceShare)
            let mock = profile(w, s), wide = profile(w * fit.width, s)
            let built = { (d: Double) in SoftGlow.tail(wide(d), cut: fit.cut) * fit.opacity }
            #expect(abs(built(0) - mock(0)) < 0.002 * mock(0), "\(w)/\(s) peak")
            #expect(abs(half(built) - half(mock)) < 0.01, "\(w)/\(s) half-height width")
            #expect(fit.cut > 0 && fit.width > 1 && fit.width < 1.15 && fit.opacity > 0.9 && fit.opacity <= 1)
            // It ends at 0 before the far tail.
            #expect(built(w / 2 + 4 * s) == 0)
        }
        #expect(SoftGlow.Fit(width: 10, blur: 3, share: 0).cut == 0)
    }

    @Test func theNoiseIsFineAndFixed() {
        var low = 1.0, high = -1.0, sum = 0.0
        for y in 0..<200 {
            for x in 0..<200 {
                let d = SoftGlow.dither(x, y)
                low = min(low, d); high = max(high, d); sum += d
                #expect(d == SoftGlow.dither(x, y))
            }
        }
        #expect(low >= -1 && high <= 1 && low < -0.9 && high > 0.9)
        #expect(abs(sum / 40_000) < 0.02)
        #expect(SoftGlow.level(0, x: 3, y: 4) == 0)
    }

    /// The center hint's light (spec section 3) as an example: every pixel within 1 level of the
    /// smooth curve; 0 from where the curve is 0; the ring-averaged profile has no step above 1
    /// level (4x contrast: no ring); alpha never under a color (premultiplied).
    @Test func aRoundLightIsOneSmoothCurveThatEndsAtZero() throws {
        func light(_ r: Double) -> Double {
            let s = FirstHello.smooth((r - 50) / 15)
            return exp(-max(0, r - 38.5) / 5.6) * (1 - s)
        }
        let scale: CGFloat = 3, radius: CGFloat = 66
        let image = try #require(SoftGlow.radial(radius: radius, scale: scale, red: 205 / 255, green: 228 / 255, blue: 1, alpha: light))
        let side = image.width
        let data = try #require(image.dataProvider?.data) as Data
        let bytes = [UInt8](data)
        var rings = [Double](repeating: 0, count: side), counts = [Double](repeating: 0, count: side)
        let mid = Double(side) / 2
        for y in 0..<side {
            for x in 0..<side {
                let i = (y * side + x) * 4
                let r = ((Double(x) + 0.5 - mid) * (Double(x) + 0.5 - mid) + (Double(y) + 0.5 - mid) * (Double(y) + 0.5 - mid)).squareRoot()
                let want = light(r / Double(scale)) * 255
                // Within the noise (0.9) and the rounding (0.5) of the curve.
                #expect(abs(Double(bytes[i + 3]) - want) <= 1.4, "pixel \(x),\(y)")
                #expect(bytes[i] <= bytes[i + 3] && bytes[i + 1] <= bytes[i + 3] && bytes[i + 2] <= bytes[i + 3])
                if r / Double(scale) >= 65 { #expect(bytes[i + 3] == 0) }
                let ring = Int(r)
                if ring < side { rings[ring] += Double(bytes[i + 3]); counts[ring] += 1 }
            }
        }
        var most = 0.0
        for k in 1..<side where counts[k] > 20 && counts[k - 1] > 20 {
            most = max(most, abs(rings[k] / counts[k] - rings[k - 1] / counts[k - 1]))
        }
        // The curve's own steepest fall per pixel is 255 x .43 / 5.6 / 3 = 6.5 levels at the
        // button's edge; the rule is about steps the curve does not have: compare with it.
        var curve = 0.0
        for k in 1..<side { curve = max(curve, abs(light(Double(k) / Double(scale)) - light(Double(k - 1) / Double(scale))) * 255) }
        #expect(most <= curve + 1)
    }
}
