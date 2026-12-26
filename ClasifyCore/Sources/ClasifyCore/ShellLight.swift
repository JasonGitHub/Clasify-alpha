import Dispatch
import Foundation

/// CLA-408: the light on the iPhone body's metal shells (Designer 2's body-build-spec.md, "Shell
/// light"): the grey tone of every pixel, as plain math, so Linux tests prove it. `ShellImages`
/// in the skins makes the picture from it. Memory only, never on disk.
public enum ShellMetal: String, CaseIterable, Sendable { case graphite, silver }

/// The radius of the phone screen's corners in points: the two on the left and the two on the
/// right (only the iPhone Duo's outer display has two values). 0 is square, and has its own edge
/// distance (`ShellLight.row`). iOS gives no public value, so this
/// is a table by screen size. Two phones of one size share a value; the difference is then
/// at most 5 points of radius, 2 points of distance at the corner's middle.
public struct ScreenCorners: Equatable, Sendable {
    public var left: Double, right: Double
    public init(left: Double, right: Double) { (self.left, self.right) = (left, right) }
    init(_ all: Double) { self.init(left: all, right: all) }

    /// For a size that the table does not know: the iPhone 15's and 16's.
    static let unknown = ScreenCorners(55)

    /// `width` and `height` in points, the phone upright. Source of the values without another
    /// name: github.com/kylebshr/ScreenCorners (read on the phones by its users).
    public static func of(width: Double, height: Double, scale: Double) -> ScreenCorners {
        switch (Int(width.rounded()), Int(height.rounded())) {
        case (466, 678): ScreenCorners(left: 0, right: 59)  // Duo outside: the Simulator's device file; its left is 8, square in the spec
        case _ where height < width * 1.8: ScreenCorners(0)  // a Home button: square corners
        case (375, 812): ScreenCorners(44)  // 12 mini, 13 mini (XS and 11 Pro: 39)
        case (414, 896): ScreenCorners(scale > 2 ? 39 : 41.5)  // XS Max, 11 Pro Max; XR, 11
        case (390, 844): ScreenCorners(47.33)  // 12, 13, 14, 16e
        case (428, 926): ScreenCorners(53.33)  // 12 and 13 Pro Max, 14 Plus
        case (393, 852), (430, 932): ScreenCorners(55)  // 14 Pro, 15, 16 and their large ones
        case (402, 874), (420, 912), (440, 956): ScreenCorners(62)  // 16 Pro, 17, Air; Pro Max: the spec too
        default: unknown
        }
    }
}

public struct ShellLight: Sendable {
    /// In pixels.
    public let width: Int, height: Int
    private let metal: ShellMetal
    private let scale: Double
    /// The corners' radii in pixels.
    private let left: Float, right: Float
    /// Silver: the smoothed base tone by v, from `vStart` in steps of 1 / `vSteps`.
    private let base: [Float]
    /// By the distance from the edge, in quarter pixels: Silver, how much to take off; Graphite,
    /// how far to go to 88. The last entry holds for everything farther in.
    private let edge: [Float]
    /// Graphite: the last map to dark, by tone in eighths from 88.
    private let dark: [Float]

    private static let vStart = -0.2, vSteps = 1500.0, vCount = 2101
    private static let slant = 0.16

    /// `width` and `height` in pixels; `scale` is pixels per point.
    public init(_ metal: ShellMetal, width: Int, height: Int, scale: Double, corners: ScreenCorners) {
        (self.metal, self.width, self.height, self.scale) = (metal, width, height, scale)
        (left, right) = (Float(corners.left * scale), Float(corners.right * scale))
        switch metal {
        case .silver:
            base = Self.silverBase(width: Double(width), height: Double(height), scale: scale)
            edge = (0...Int((120 * scale * 4).rounded(.up))).map { i in
                let d = Double(i) / 4 / scale, t = min(d / 76.7, 1), s = t * t * (3 - 2 * t)
                return Float(42 * pow(1 - s, 1.6) + 88 * exp(-d / 8.67))
            }
            dark = []
        case .graphite:
            base = []
            let amounts = [0.98, 0.80, 0.62, 0.47, 0.38, 0.29, 0.22, 0.16, 0.10, 0.07, 0.04, 0.02, 0]
            edge = (0...Int((36 * scale * 4).rounded(.up))).map { i in Float(Self.at(Double(i) / 4 / scale / 3, amounts)) }
            dark = (0...(8 * (238 - 88))).map { i in
                Float(Self.line(88 + Double(i) / 8, [88, 118, 175, 210, 238], [12, 24, 40, 58, 80]))
            }
        }
    }

    /// Silver's tones by v, smoothed. The spec's two blurs of 32 points on a picture that changes
    /// only along v are one blur along v.
    private static func silverBase(width: Double, height: Double, scale: Double) -> [Float] {
        let raw = (0..<vCount).map { i in
            line(vStart + Double(i) / vSteps, [0, 0.05, 0.25, 0.55, 0.68, 0.80, 0.92, 1], [192, 206, 214, 238, 220, 194, 162, 138])
        }
        let sigma = 32 * 2.0.squareRoot() * scale * hypot(1 / height, slant / width) * vSteps
        let reach = Int((3.5 * sigma).rounded(.up))
        let weights = (-reach...reach).map { exp(-0.5 * pow(Double($0) / sigma, 2)) }
        let sum = weights.reduce(0, +)
        return (0..<vCount).map { i in
            var tone = 0.0
            for j in 0..<weights.count { tone += weights[j] * raw[min(max(i + j - reach, 0), vCount - 1)] }
            return Float(tone / sum)
        }
    }

    /// Straight lines through the points (`xs`, `ys`), flat outside them.
    private static func line(_ x: Double, _ xs: [Double], _ ys: [Double]) -> Double {
        guard x > xs[0] else { return ys[0] }
        for i in 1..<xs.count where x <= xs[i] {
            return ys[i - 1] + (ys[i] - ys[i - 1]) * (x - xs[i - 1]) / (xs[i] - xs[i - 1])
        }
        return ys[ys.count - 1]
    }

    /// Straight lines through values one step apart.
    private static func at(_ x: Double, _ ys: [Double]) -> Double {
        let i = min(max(Int(x), 0), ys.count - 2)
        return ys[i] + (ys[i + 1] - ys[i]) * min(max(x - Double(i), 0), 1)
    }

    /// Graphite's tones on the phone's left and right side, from the top in steps of 5 %.
    private static let graphiteLeft: [Double] = [
        207, 207, 209, 209, 210, 210, 212, 217, 225, 232, 235, 235, 232, 225, 216, 206, 190, 167, 140, 122, 106]
    private static let graphiteRight: [Double] = [
        210, 210, 211, 210, 212, 218, 226, 233, 235, 235, 231, 224, 216, 211, 210, 204, 189, 166, 140, 123, 106]

    /// One row's tones, 0...255, before the dither: `body` gets each x with its tone.
    @inline(__always)
    private func row(_ y: Int, _ body: (_ x: Int, _ tone: Float) -> Void) {
        let w = Float(width), fromTop = Float(y) + 0.5, ey = min(fromTop, Float(height) - fromTop)
        let down = Double(fromTop) / Double(height)
        // Silver: where the row starts in `base`, and its step per pixel.
        let v0 = Float((down - Self.slant / 2 - Self.vStart) * Self.vSteps), dv = Float(Self.slant * Self.vSteps) / w
        // Graphite: the row's two sides.
        let l = Float(Self.at(down * 20, Self.graphiteLeft)), r = Float(Self.at(down * 20, Self.graphiteRight))
        let lastEdge = edge.count - 1
        for x in 0..<width {
            let fromLeft = Float(x) + 0.5, ex = min(fromLeft, w - fromLeft)
            let radius = fromLeft < w / 2 ? left : right
            var d = min(ex, ey)
            if radius == 0 {
                // Square: the nearest edge alone would draw a diagonal line in the corner (spec).
                d = ex * ey / (ex * ex + ey * ey).squareRoot()
            } else if ex < radius && ey < radius {
                let (cx, cy) = (radius - ex, radius - ey)
                d = max(radius - (cx * cx + cy * cy).squareRoot(), 0)
            }
            let e = edge[min(Int(d * 4 + 0.5), lastEdge)]
            switch metal {
            case .silver:
                let v = v0 + dv * fromLeft, i = Int(v)
                body(x, max(base[i] + (base[i + 1] - base[i]) * (v - Float(i)) - e, 60))
            case .graphite:
                let tone = l + (r - l) * fromLeft / w
                body(x, dark[Int((tone + (88 - tone) * e - 88) * 8 + 0.5)])
            }
        }
    }

    /// The tone at a pixel before the dither, for tests.
    func tone(_ x: Int, _ y: Int) -> Double {
        var found: Float = 0
        row(y) { if $0 == x { found = $1 } }
        return Double(found)
    }

    /// 0..<1 from the pixel's place, the same hash as `SoftGlow.dither`: the grain never moves.
    @inline(__always)
    private static func grain(_ x: Int, _ y: Int) -> Float {
        var h = UInt32(truncatingIfNeeded: (x &* 73_856_093) ^ (y &* 19_349_663))
        h ^= h >> 13
        h = h &* 0x5bd1_e995
        h ^= h >> 15
        return Float(h & 0xffff) / 65_536
    }

    /// The whole picture: 4 bytes a pixel, the tone in the first three and 255 in the last, no
    /// padding. Each pixel is rounded up or down by the grain (a dither of one level), so no
    /// band shows. The rows are drawn in parts at the same time.
    public func pixels() -> Data {
        var data = Data(count: width * height * 4)
        let (width, height, parts) = (width, height, 8)
        data.withUnsafeMutableBytes { bytes in
            // Safe: each part writes only its own rows, and all parts end before this call returns.
            nonisolated(unsafe) let out = bytes.bindMemory(to: UInt32.self)
            DispatchQueue.concurrentPerform(iterations: parts) { part in
                for y in (height * part / parts)..<(height * (part + 1) / parts) {
                    row(y) { x, tone in
                        let level = UInt32(tone + Self.grain(x, y))
                        out[y * width + x] = (0xff00_0000 | level << 16 | level << 8 | level).littleEndian
                    }
                }
            }
        }
        return data
    }
}

/// CLA-408: which shell pictures stay in memory. The shown one always; both while the person can
/// choose a body, so a change shows at once. The black shell needs none.
public struct ShellKeep: Equatable, Sendable {
    private var used: ShellMetal?
    private var choosing = false
    public init() {}

    /// What to draw and what to drop now; both are empty when nothing changed.
    public struct Step: Equatable, Sendable {
        public var draw: [ShellMetal], drop: [ShellMetal]
        public init(draw: [ShellMetal] = [], drop: [ShellMetal] = []) { (self.draw, self.drop) = (draw, drop) }
    }

    public mutating func step(used now: ShellMetal?, choosing open: Bool) -> Step {
        defer { (used, choosing) = (now, open) }
        guard now != used || open != choosing else { return Step() }
        // Choosing: all at its start, and then only one that a memory warning took.
        if open { return Step(draw: choosing ? [now].compactMap(\.self) : ShellMetal.allCases) }
        return Step(draw: [now].compactMap(\.self), drop: ShellMetal.allCases.filter { $0 != now })
    }

    /// A memory warning drops the one not shown. It comes back when it is used, or when the
    /// person next comes to choose.
    public func memoryWarning() -> Step { Step(drop: ShellMetal.allCases.filter { $0 != used }) }
}

extension AppState {
    /// The person can choose a body here, so both metal shells stay ready. A stand-in: Settings
    /// alone, until the Body menu's `choosesBody` adds its own screens.
    public var shellsWanted: Bool { stack.last?.screen == .settings }
}
