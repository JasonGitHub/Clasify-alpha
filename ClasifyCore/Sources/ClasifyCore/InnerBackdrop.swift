import Foundation

/// #1170: the Duo inner display's background: the middle album's own cover, blurred wide and
/// dark, tinted with its strongest color. Designer 2's recipe (`design-review/iphone-cx/duo/bg.py`,
/// which made the mock's `b/*.png`), at a quarter of its size: the skin draws it enlarged with
/// smoothing, so a wide blur loses nothing. Plain math on RGBA bytes, tested on Linux.
public enum InnerBackdrop {
    /// A color, each part 0...1.
    public struct RGB: Equatable, Sendable {
        public var r: Double, g: Double, b: Double
        public init(_ r: Double, _ g: Double, _ b: Double) { (self.r, self.g, self.b) = (r, g, b) }
    }

    /// RGBA bytes (alpha 255), rows from the top.
    public struct Picture: Equatable, Sendable {
        public let width: Int, height: Int
        public let rgba: [UInt8]
    }

    /// The picture's size: a quarter of the recipe's 476 x 335, which is half the screen.
    public static let width = 119, height = 84
    /// The work canvas around it, so the blur reaches past the picture's edges as the recipe's does.
    static let canvasWidth = 179, canvasHeight = 144, margin = 30
    /// The recipe's blur (62 at 476 wide), at this size: three box blurs of this radius.
    static let boxRadius = 15

    /// The album's strongest color, dark (value 0.30, saturation at most 0.62): the background's
    /// tint, and the open album's page color. A grey cover gets an almost grey tint.
    public static func tint(rgba: [UInt8], width: Int, height: Int) -> RGB {
        let n = 60
        var colors: [RGB] = [], weights: [Double] = [], bins: [Int] = []
        for y in 0..<n {
            for x in 0..<n {
                let c = average(rgba, width, height, x0: Double(x) / Double(n), y0: Double(y) / Double(n),
                                x1: Double(x + 1) / Double(n), y1: Double(y + 1) / Double(n))
                let (h, s, v) = hsv(c)
                colors.append(c)
                weights.append(pow(s, 1.5) * v + 0.002)
                bins.append(Int(h * 18) % 18)
            }
        }
        var t = [Double](repeating: 0, count: 18)
        for (b, w) in zip(bins, weights) { t[b] += w }
        let smooth = (0..<18).map { t[$0] + 0.5 * t[($0 + 17) % 18] + 0.5 * t[($0 + 1) % 18] }
        let k = smooth.indices.max { smooth[$0] < smooth[$1] } ?? 0  // the first of equal ones, as argmax
        let near: Set<Int> = [(k + 17) % 18, k, (k + 1) % 18]
        var sum = RGB(0, 0, 0), total = 0.0
        for i in colors.indices where near.contains(bins[i]) {
            sum.r += colors[i].r * weights[i]; sum.g += colors[i].g * weights[i]; sum.b += colors[i].b * weights[i]
            total += weights[i]
        }
        let c = total > 0 ? RGB(sum.r / total, sum.g / total, sum.b / total) : RGB(0, 0, 0)
        let (h, saturation, _) = hsv(c)
        var s = saturation
        if weights.reduce(0, +) / Double(weights.count) < 0.03 { s *= 0.12 }
        return rgb(h: h, s: min(s, 0.62), v: 0.30)
    }

    /// The background picture of a cover. `seed` makes the fine noise (no bands) the same each time.
    public static func make(rgba: [UInt8], width: Int, height: Int, seed: UInt64 = 1) -> Picture {
        let tint = tint(rgba: rgba, width: width, height: height)
        // The cover fills the canvas's width; the canvas starts 70 / 716 down it, as the recipe crops.
        var canvas = [[Double]](repeating: [Double](repeating: 0, count: canvasWidth * canvasHeight), count: 3)
        for y in 0..<canvasHeight {
            for x in 0..<canvasWidth {
                let u = (Double(x) + 0.5) / Double(canvasWidth), v = (70 + (Double(y) + 0.5) * 4) / 716
                let c = sample(rgba, width, height, u, v)
                let i = y * canvasWidth + x
                canvas[0][i] = c.r * 255; canvas[1][i] = c.g * 255; canvas[2][i] = c.b * 255
            }
        }
        for p in 0..<3 { for _ in 0..<3 { canvas[p] = boxBlur(canvas[p], canvasWidth, canvasHeight, boxRadius) } }
        // The picture: the canvas's middle, more color, darker, tinted, lighter at the top.
        var px = [[Double]](repeating: [0, 0, 0], count: Self.width * Self.height)
        for y in 0..<Self.height {
            for x in 0..<Self.width {
                let i = (y + margin) * canvasWidth + x + margin
                let c = [canvas[0][i], canvas[1][i], canvas[2][i]]
                let g = (c[0] + c[1] + c[2]) / 3
                px[y * Self.width + x] = c.map { g + ($0 - g) * 1.25 }
            }
        }
        let lum = px.reduce(0) { $0 + ($1[0] + $1[1] + $1[2]) / 3 } / Double(px.count)
        let dim = min(0.55, 58 / max(lum, 1))
        let t = [tint.r * 255, tint.g * 255, tint.b * 255], tm = max((t[0] + t[1] + t[2]) / 3, 1)
        var random = SplitMix(seed)
        var out = [UInt8](repeating: 255, count: Self.width * Self.height * 4)
        for y in 0..<Self.height {
            let fall = 1.08 + (0.72 - 1.08) * Double(y) / Double(Self.height - 1)
            for x in 0..<Self.width {
                let c = px[y * Self.width + x].map { $0 * dim }
                let g = (c[0] + c[1] + c[2]) / 3
                for p in 0..<3 {
                    let v = (c[p] * 0.45 + t[p] * g / tm * 0.55 + t[p] * 0.16) * fall + random.unit()
                    out[(y * Self.width + x) * 4 + p] = UInt8(min(max(v, 0), 255))
                }
            }
        }
        return Picture(width: Self.width, height: Self.height, rgba: out)
    }

    // MARK: - Parts

    /// The mean color of the cover's part from (x0, y0) to (x1, y1), in 0...1 of its sides: the
    /// pixels whose centers are in it (the nearest one when none is).
    static func average(_ rgba: [UInt8], _ w: Int, _ h: Int, x0: Double, y0: Double, x1: Double, y1: Double) -> RGB {
        guard w > 0, h > 0, rgba.count >= w * h * 4 else { return RGB(0, 0, 0) }
        let xa = Int((x0 * Double(w) - 0.5).rounded(.up)), xb = Int((x1 * Double(w) - 0.5).rounded(.up)) - 1
        let ya = Int((y0 * Double(h) - 0.5).rounded(.up)), yb = Int((y1 * Double(h) - 0.5).rounded(.up)) - 1
        let xs = xa <= xb ? max(xa, 0)...min(xb, w - 1) : clampIndex((x0 + x1) / 2, w)...clampIndex((x0 + x1) / 2, w)
        let ys = ya <= yb ? max(ya, 0)...min(yb, h - 1) : clampIndex((y0 + y1) / 2, h)...clampIndex((y0 + y1) / 2, h)
        var r = 0.0, g = 0.0, b = 0.0, n = 0.0
        for y in ys { for x in xs { let i = (y * w + x) * 4; r += Double(rgba[i]); g += Double(rgba[i + 1]); b += Double(rgba[i + 2]); n += 1 } }
        return RGB(r / n / 255, g / n / 255, b / n / 255)
    }

    static func clampIndex(_ t: Double, _ n: Int) -> Int { min(max(Int(t * Double(n)), 0), n - 1) }

    /// The cover's color at (u, v) in 0...1 of its sides, between its four nearest pixels.
    static func sample(_ rgba: [UInt8], _ w: Int, _ h: Int, _ u: Double, _ v: Double) -> RGB {
        guard w > 0, h > 0, rgba.count >= w * h * 4 else { return RGB(0, 0, 0) }
        let fx = min(max(u * Double(w) - 0.5, 0), Double(w - 1)), fy = min(max(v * Double(h) - 0.5, 0), Double(h - 1))
        let x0 = Int(fx), y0 = Int(fy), x1 = min(x0 + 1, w - 1), y1 = min(y0 + 1, h - 1)
        let ax = fx - Double(x0), ay = fy - Double(y0)
        func at(_ x: Int, _ y: Int, _ p: Int) -> Double { Double(rgba[(y * w + x) * 4 + p]) }
        func mix(_ p: Int) -> Double {
            let top = at(x0, y0, p) * (1 - ax) + at(x1, y0, p) * ax, bottom = at(x0, y1, p) * (1 - ax) + at(x1, y1, p) * ax
            return (top * (1 - ay) + bottom * ay) / 255
        }
        return RGB(mix(0), mix(1), mix(2))
    }

    /// A box blur of `r` on each side, the edge pixels held past the edges.
    static func boxBlur(_ v: [Double], _ w: Int, _ h: Int, _ r: Int) -> [Double] {
        let n = Double(2 * r + 1)
        var rows = v
        for y in 0..<h {
            var sum = 0.0
            for k in -r...r { sum += v[y * w + min(max(k, 0), w - 1)] }
            for x in 0..<w {
                rows[y * w + x] = sum / n
                sum += v[y * w + min(x + r + 1, w - 1)] - v[y * w + max(x - r, 0)]
            }
        }
        var out = rows
        for x in 0..<w {
            var sum = 0.0
            for k in -r...r { sum += rows[min(max(k, 0), h - 1) * w + x] }
            for y in 0..<h {
                out[y * w + x] = sum / n
                sum += rows[min(y + r + 1, h - 1) * w + x] - rows[max(y - r, 0) * w + x]
            }
        }
        return out
    }

    /// Python's `colorsys.rgb_to_hsv`.
    static func hsv(_ c: RGB) -> (h: Double, s: Double, v: Double) {
        let hi = max(c.r, c.g, c.b), lo = min(c.r, c.g, c.b)
        guard hi > lo else { return (0, 0, hi) }
        let d = hi - lo, s = d / hi
        let rc = (hi - c.r) / d, gc = (hi - c.g) / d, bc = (hi - c.b) / d
        var h = c.r == hi ? bc - gc : c.g == hi ? 2 + rc - bc : 4 + gc - rc
        h = (h / 6).truncatingRemainder(dividingBy: 1)
        if h < 0 { h += 1 }
        return (h, s, hi)
    }

    /// Python's `colorsys.hsv_to_rgb`.
    static func rgb(h: Double, s: Double, v: Double) -> RGB {
        guard s > 0 else { return RGB(v, v, v) }
        let i = Int(h * 6) % 6, f = h * 6 - Double(Int(h * 6))
        let p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f))
        switch i {
        case 0: return RGB(v, t, p)
        case 1: return RGB(q, v, p)
        case 2: return RGB(p, v, t)
        case 3: return RGB(p, q, v)
        case 4: return RGB(t, p, v)
        default: return RGB(v, p, q)
        }
    }

    /// A small fixed random source (SplitMix64), for the fine noise.
    struct SplitMix {
        var state: UInt64
        init(_ seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        /// 0 ..< 1.
        mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    }
}
