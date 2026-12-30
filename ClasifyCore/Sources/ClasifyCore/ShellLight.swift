import Dispatch
import Foundation

/// CLA-408, CLA-445: the iPhone body's metal shells. `graphite` is the Mac's black shell, shown
/// as "Black". `ShellLight` draws the Mac's body at the phone's size as plain math, so Linux tests
/// prove it; `ShellImages` in the skins makes the picture from it. Memory only, never on disk.
public enum ShellMetal: String, CaseIterable, Sendable { case graphite, silver }

/// The radius of the phone screen's corners in points: the two on the left and the two on the
/// right (only the iPhone Duo's outer display has two values). 0 is square. iOS gives no public
/// value, so this is a table by screen size. Two phones of one size share a value; the difference
/// is then at most 5 points of radius, 2 points of distance at the corner's middle.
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
        case (466, 678): ScreenCorners(left: 8, right: 59)  // Duo outside: the Simulator's device file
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

/// A shell's looks as numbers, from the Mac's own drawing (`BL` and `Grain` in the skins).
public struct ShellPaint: Sendable {
    /// One stop of a gradient: its place, 0...1, and its color, 0...1 and not premultiplied.
    public struct Stop: Sendable {
        public var at: Double, red: Double, green: Double, blue: Double, opacity: Double
        public init(at: Double, red: Double, green: Double, blue: Double, opacity: Double) {
            (self.at, self.red, self.green, self.blue, self.opacity) = (at, red, green, blue, opacity)
        }
    }
    /// The body's tone from top to bottom.
    public var tone: [Stop]
    /// Black over it: from left to right, and from top to bottom. Only the opacity counts.
    public var side: [Stop], line: [Stop]
    /// The opacity of the black line 1 point wide inside the phone's edge.
    public var edge: Double
    /// The grain: a square tile of `tilePoints` points, premultiplied RGBA, and its opacity.
    public var tile: [UInt8], tilePoints: Int, grain: Double
    public init(tone: [Stop], side: [Stop], line: [Stop], edge: Double, tile: [UInt8], tilePoints: Int, grain: Double) {
        (self.tone, self.side, self.line, self.edge) = (tone, side, line, edge)
        (self.tile, self.tilePoints, self.grain) = (tile, tilePoints, grain)
    }
}

public struct ShellLight: Sendable {
    /// In pixels.
    public let width: Int, height: Int
    /// The edge line's width and the corners' radii inside it, in pixels.
    private let border: Float, left: Float, right: Float
    /// How much of the light the edge line leaves.
    private let edge: Float
    /// Each row's color with the top line, and how much of it the side shade leaves in each column.
    private let rows: [SIMD4<Float>], columns: [Float]
    /// The grain at the phone's pixels, `side` by `side`: gray times opacity, and the opacity.
    private let grain: [SIMD2<Float>], side: Int

    /// `width` and `height` in pixels; `scale` is pixels per point.
    public init(_ paint: ShellPaint, width: Int, height: Int, scale: Double, corners: ScreenCorners) {
        (self.width, self.height) = (width, height)
        border = Float(scale)
        (left, right) = (Float(max(corners.left - 1, 0) * scale), Float(max(corners.right - 1, 0) * scale))
        edge = Float(1 - paint.edge)
        rows = (0..<height).map { y in
            let at = (Double(y) + 0.5) / Double(height)
            return Self.color(paint.tone, at) * (1 - Self.color(paint.line, at).w)
        }
        columns = (0..<width).map { x in 1 - Self.color(paint.side, (Double(x) + 0.5) / Double(width)).w }
        side = Int((Double(paint.tilePoints) * scale).rounded())
        grain = Self.grain(paint, side: side)
    }

    /// A gradient's color at a place: straight lines between the stops, flat outside them.
    private static func color(_ stops: [ShellPaint.Stop], _ at: Double) -> SIMD4<Float> {
        func value(_ s: ShellPaint.Stop) -> SIMD4<Double> { [s.red, s.green, s.blue, s.opacity] }
        guard let after = stops.firstIndex(where: { $0.at > at }) else { return SIMD4<Float>(value(stops[stops.count - 1])) }
        guard after > 0 else { return SIMD4<Float>(value(stops[0])) }
        let (a, b) = (stops[after - 1], stops[after])
        return SIMD4<Float>(value(a) + (value(b) - value(a)) * ((at - a.at) / (b.at - a.at)))
    }

    /// The tile at the phone's pixels: straight lines between its own pixels, and round its edges.
    private static func grain(_ paint: ShellPaint, side: Int) -> [SIMD2<Float>] {
        let own = Int(Double(paint.tile.count / 4).squareRoot().rounded()), step = Double(own) / Double(side)
        func at(_ x: Int, _ y: Int) -> SIMD2<Float> {
            let i = ((y + own) % own * own + (x + own) % own) * 4
            return [Float(paint.tile[i]), Float(paint.tile[i + 3])] * Float(paint.grain / 255)
        }
        return (0..<(side * side)).map { i in
            let u = (Double(i % side) + 0.5) * step - 0.5, v = (Double(i / side) + 0.5) * step - 0.5
            let x = Int(u.rounded(.down)), y = Int(v.rounded(.down))
            let (fx, fy) = (Float(u - Double(x)), Float(v - Double(y)))
            let top = at(x, y) * (1 - fx) + at(x + 1, y) * fx, bottom = at(x, y + 1) * (1 - fx) + at(x + 1, y + 1) * fx
            return top * (1 - fy) + bottom * fy
        }
    }

    /// How much of a pixel lies inside the edge line, 0...1.
    @inline(__always)
    private func inside(_ x: Int, _ y: Int) -> Float {
        let fromLeft = Float(x) + 0.5, fromTop = Float(y) + 0.5
        let radius = fromLeft < Float(width) / 2 ? left : right
        let dx = border + radius - min(fromLeft, Float(width) - fromLeft)
        let dy = border + radius - min(fromTop, Float(height) - fromTop)
        let out = dx > 0 && dy > 0 ? (dx * dx + dy * dy).squareRoot() : max(dx, dy)
        return min(max(radius + 0.5 - out, 0), 1)
    }

    /// CSS `overlay` of premultiplied grain on a light of 0...1: `gray` twice it, `opacity` its own.
    @inline(__always)
    private static func overlay(_ gray: Float, _ opacity: Float, on light: Float) -> Float {
        light <= 0.5 ? light * (1 - opacity + gray) : light * (1 + opacity - gray) + (gray - opacity)
    }

    /// One row's colors, red, green and blue, 0...255.
    @inline(__always)
    private func row(_ y: Int, _ body: (_ x: Int, _ red: Float, _ green: Float, _ blue: Float) -> Void) {
        let tone = rows[y], inset = Int(border)
        let corner = inset + Int(max(left, right).rounded(.up)), middle = y >= corner && y < height - corner
        // The grain starts at the edge line's inner corner, as the Mac's does.
        let ty = (y - inset + side) % side * side
        var tx = (side - inset) % side
        for x in 0..<width {
            let far = middle ? x > inset && x < width - 1 - inset : x >= corner && x < width - corner && y > inset && y < height - 1 - inset
            let inside = far ? 1 : inside(x, y)
            let light = columns[x] * (1 - (1 - inside) * (1 - edge))
            let g = grain[ty + tx] * inside, gray = 2 * g.x
            tx = tx + 1 == side ? 0 : tx + 1
            body(x, Self.overlay(gray, g.y, on: tone.x * light) * 255, Self.overlay(gray, g.y, on: tone.y * light) * 255,
                 Self.overlay(gray, g.y, on: tone.z * light) * 255)
        }
    }

    /// The red, green and blue at a pixel, 0...255, for tests.
    func color(_ x: Int, _ y: Int) -> SIMD3<Float> {
        var found = SIMD3<Float>()
        row(y) { if $0 == x { found = [$1, $2, $3] } }
        return found
    }

    /// The whole picture: 4 bytes a pixel, blue, green, red and 255, no padding. The rows are
    /// drawn in parts at the same time.
    public func pixels() -> Data {
        var data = Data(count: width * height * 4)
        let (width, height, parts) = (width, height, 8)
        data.withUnsafeMutableBytes { bytes in
            // Safe: each part writes only its own rows, and all parts end before this call returns.
            nonisolated(unsafe) let out = bytes.bindMemory(to: UInt32.self)
            DispatchQueue.concurrentPerform(iterations: parts) { part in
                for y in (height * part / parts)..<(height * (part + 1) / parts) {
                    row(y) { x, red, green, blue in
                        let (r, g, b) = (UInt32(red + 0.5), UInt32(green + 0.5), UInt32(blue + 0.5))
                        out[y * width + x] = (0xff00_0000 | r << 16 | g << 8 | b).littleEndian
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
