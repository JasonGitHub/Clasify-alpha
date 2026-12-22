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
                let cell = 1 / Double(n)
                let x0: Double = Double(x) * cell, y0: Double = Double(y) * cell
                let c = average(rgba, width, height, x0: x0, y0: y0, x1: x0 + cell, y1: y0 + cell)
                let (h, s, v) = hsv(c)
                colors.append(c)
                weights.append(pow(s, 1.5) * v + 0.002)
                bins.append(Int(h * 18) % 18)
            }
        }
        var t = [Double](repeating: 0, count: 18)
        for (b, w) in zip(bins, weights) { t[b] += w }
        let smooth: [Double] = (0..<18).map { (i: Int) -> Double in
            let left: Double = t[(i + 17) % 18], right: Double = t[(i + 1) % 18]
            return t[i] + 0.5 * left + 0.5 * right
        }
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
                let u: Double = (Double(x) + 0.5) / Double(canvasWidth)
                let down: Double = (Double(y) + 0.5) * 4
                let v: Double = (70 + down) / 716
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
                let c: [Double] = [canvas[0][i], canvas[1][i], canvas[2][i]]
                let cSum: Double = c[0] + c[1] + c[2]
                let g: Double = cSum / 3
                px[y * Self.width + x] = c.map { (v: Double) -> Double in g + (v - g) * 1.25 }
            }
        }
        var lumSum = 0.0
        for c in px { lumSum += (c[0] + c[1] + c[2]) / 3 }
        let lum = lumSum / Double(px.count)
        let dim = min(0.55, 58 / max(lum, 1))
        let t: [Double] = [tint.r * 255, tint.g * 255, tint.b * 255]
        let tSum: Double = t[0] + t[1] + t[2]
        let tm: Double = max(tSum / 3, 1)
        var random = SplitMix(seed)
        var out = [UInt8](repeating: 255, count: Self.width * Self.height * 4)
        for y in 0..<Self.height {
            let row: Double = Double(y) / Double(Self.height - 1)
            let fall: Double = 1.08 - 0.36 * row
            for x in 0..<Self.width {
                let c: [Double] = px[y * Self.width + x].map { $0 * dim }
                let cSum: Double = c[0] + c[1] + c[2]
                let g: Double = cSum / 3
                for p in 0..<3 {
                    let own: Double = c[p] * 0.45
                    let tinted: Double = t[p] * g / tm * 0.55
                    let lift: Double = t[p] * 0.16
                    let v: Double = (own + tinted + lift) * fall + random.unit()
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
        let xs = cells(x0, x1, w), ys = cells(y0, y1, h)
        var r = 0.0, g = 0.0, b = 0.0, n = 0.0
        for y in ys {
            for x in xs {
                let i = (y * w + x) * 4
                r += Double(rgba[i]); g += Double(rgba[i + 1]); b += Double(rgba[i + 2]); n += 1
            }
        }
        return RGB(r / n / 255, g / n / 255, b / n / 255)
    }

    /// The pixels of `n` whose centers lie in `a ..< b` (0...1 of the side), or the nearest one.
    static func cells(_ a: Double, _ b: Double, _ n: Int) -> ClosedRange<Int> {
        let size = Double(n)
        let first = Int((a * size - 0.5).rounded(.up)), last = Int((b * size - 0.5).rounded(.up)) - 1
        if first <= last { return max(first, 0)...min(last, n - 1) }
        let mid = (a + b) / 2
        let one = min(max(Int(mid * size), 0), n - 1)
        return one...one
    }

    /// The cover's color at (u, v) in 0...1 of its sides, between its four nearest pixels.
    static func sample(_ rgba: [UInt8], _ w: Int, _ h: Int, _ u: Double, _ v: Double) -> RGB {
        guard w > 0, h > 0, rgba.count >= w * h * 4 else { return RGB(0, 0, 0) }
        let fx: Double = min(max(u * Double(w) - 0.5, 0), Double(w - 1))
        let fy: Double = min(max(v * Double(h) - 0.5, 0), Double(h - 1))
        let x0 = Int(fx), y0 = Int(fy), x1 = min(x0 + 1, w - 1), y1 = min(y0 + 1, h - 1)
        let ax = fx - Double(x0), ay = fy - Double(y0)
        func at(_ x: Int, _ y: Int, _ p: Int) -> Double { Double(rgba[(y * w + x) * 4 + p]) }
        func mix(_ p: Int) -> Double {
            let top: Double = at(x0, y0, p) * (1 - ax) + at(x1, y0, p) * ax
            let bottom: Double = at(x0, y1, p) * (1 - ax) + at(x1, y1, p) * ax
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
        var h: Double
        if c.r == hi { h = bc - gc } else if c.g == hi { h = 2 + rc - bc } else { h = 4 + gc - rc }
        h = (h / 6).truncatingRemainder(dividingBy: 1)
        if h < 0 { h += 1 }
        return (h, s, hi)
    }

    /// Python's `colorsys.hsv_to_rgb`.
    static func rgb(h: Double, s: Double, v: Double) -> RGB {
        guard s > 0 else { return RGB(v, v, v) }
        let six: Double = h * 6
        let i = Int(six) % 6
        let f: Double = six - Double(Int(six))
        let p: Double = v * (1 - s), q: Double = v * (1 - s * f), t: Double = v * (1 - s * (1 - f))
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
