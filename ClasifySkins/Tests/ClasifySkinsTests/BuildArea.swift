import Foundation

/// CLA-408: a part of the device's picture, compared byte by byte between two builds.
enum BuildArea {
    /// Every pixel.
    case whole
    /// The screen in points. Left out: its outermost point and its four round corners, which
    /// blend with the border, and the border is one of the five parts.
    case screen(CGRect)
    /// Everything outside the screen (the shell, the border, the wheel), 1 point clear of it.
    case around(CGRect)

    /// The corners left out of `screen`: the glass's 6 point corner and the edge's point.
    static let corner: CGFloat = 7

    /// The pixel columns of row `y` in the area, for a picture of `width` pixels at `scale`.
    func columns(row y: Int, width: Int, scale: CGFloat) -> [Range<Int>] {
        func clamp(_ x: CGFloat) -> Int { min(max(Int(x), 0), width) }
        switch self {
        case .whole: return [0..<width]
        case .screen(let screen):
            let top = CGFloat(y) / scale, bottom = CGFloat(y + 1) / scale
            guard top >= screen.minY + 1, bottom <= screen.maxY - 1 else { return [] }
            let side = top < screen.minY + Self.corner || bottom > screen.maxY - Self.corner ? Self.corner : 1
            let low = clamp(((screen.minX + side) * scale).rounded(.up)), high = clamp(((screen.maxX - side) * scale).rounded(.down))
            return low < high ? [low..<high] : []
        case .around(let screen):
            let top = CGFloat(y) / scale, bottom = CGFloat(y + 1) / scale
            if bottom <= screen.minY - 1 || top >= screen.maxY + 1 { return [0..<width] }
            let left = clamp(((screen.minX - 1) * scale).rounded(.down)), right = clamp(((screen.maxX + 1) * scale).rounded(.up))
            return [0..<left, right..<width]
        }
    }

    /// How many pixels of the area differ, and how many it has. `a` and `b` are pictures of the
    /// same size: `rowBytes` bytes a row, `pixel` bytes a pixel.
    func differing(_ a: UnsafePointer<UInt8>, _ b: UnsafePointer<UInt8>, width: Int, height: Int, rowBytes: Int,
                   pixel: Int, scale: CGFloat) -> (pixels: Int, of: Int) {
        var pixels = 0, all = 0
        for y in 0..<height {
            for part in columns(row: y, width: width, scale: scale) where !part.isEmpty {
                all += part.count
                let start = y * rowBytes + part.lowerBound * pixel
                // `memcmp` is optimized code; the slow count runs only on rows that differ.
                guard memcmp(a + start, b + start, part.count * pixel) != 0 else { continue }
                for x in 0..<part.count where memcmp(a + start + x * pixel, b + start + x * pixel, pixel) != 0 { pixels += 1 }
            }
        }
        return (pixels, all)
    }
}
