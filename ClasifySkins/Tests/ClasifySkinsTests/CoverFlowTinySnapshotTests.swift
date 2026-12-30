import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-308 part 1 (Jason "Yes" 19:40 JST 12-17, mock A): a Cover Flow cover that is not in memory
/// draws its small copy (128 px), scaled up smoothly, not the notes square; a cover with no copy
/// keeps the square; a real cover draws as before. Real-size pictures (2x and 1x; SE and Pro Max;
/// White and Blue) for Designer 2's MATCH: `phone-<phone>-cla308-tiny-<state>-<glass>[-1x].png`,
/// state `soft` (every cover a small copy), `mixed` (the middle sharp, the sides soft), `sharp`,
/// `none` (no copy: the notes square, as today).
extension PocketSnapshotTests {
    /// A cover with detail, so softness shows: four colours, thin diagonal lines and a ring, `side` px.
    static func detailCover(_ side: Int) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let s = CGFloat(side), h = s / 2
        for (i, rgb) in [(0.85, 0.2, 0.15), (0.15, 0.45, 0.8), (0.95, 0.75, 0.2), (0.2, 0.6, 0.35)].enumerated() {
            c.setFillColor(CGColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1))
            c.fill(CGRect(x: CGFloat(i % 2) * h, y: CGFloat(i / 2) * h, width: h, height: h))
        }
        c.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        c.setLineWidth(s / 200)
        for k in stride(from: -s, to: s, by: s / 20) {
            c.move(to: CGPoint(x: k, y: 0))
            c.addLine(to: CGPoint(x: k + s, y: s))
        }
        c.strokePath()
        c.setLineWidth(s / 40)
        c.strokeEllipse(in: CGRect(x: s * 0.25, y: s * 0.25, width: s * 0.5, height: s * 0.5))
        return c.makeImage()
    }

    /// A cover in one flat colour of its own (from its ID), for the edge map.
    static func flatCover(_ id: String) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // FNV-1a, so neighbour IDs ("c1", "c2") get far apart colours (CI on 848fc5c: a plain sum
        // gave two neighbour covers 116 and 117 levels, and their edge went unmapped). Each
        // channel 128-255, so even a cover's 12 % darker side edge is a step of 15+ levels.
        let n = id.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        c.setFillColor(CGColor(srgbRed: CGFloat(128 + (n & 127)) / 255, green: CGFloat(128 + ((n >> 7) & 127)) / 255,
                               blue: CGFloat(128 + ((n >> 14) & 127)) / 255, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        return c.makeImage()
    }

    /// `image` drawn into `side` px with high quality, as `TinyCoverTier.scaled` makes the copy.
    static func scaled(_ image: CGImage, _ side: Int) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return c.makeImage()
    }


    /// With every cover sharp the small copies under them change nothing (at most the cover's
    /// own edge pixels, where the copy under it adds to the edge's smoothing), and with no copy
    /// the strip is today's, pixel for pixel.

    /// CLA-371: inside the copy's 0.3 s (`softKept`) the strip draws as before this fix, byte
    /// for byte: as a copy that never goes (no arrival time known, so no redraw is planned). The
    /// edge rows drawn darker inside the fade stay as they were (Pro Max, 2x).

    /// CLA-371: a cover whose small copy goes gets exactly one redraw, at its arrival plus
    /// `softKept`, and none after; with no end, or an end that has passed, none.

    /// CLA-371: the end is the drawn picture's arrival plus `softKept`, and `soft` gives the copy
    /// until then and nil from then on. A strip of 16 covers that all came at once plans one
    /// redraw per cover, no more.

    /// CLA-371: the copy's inset is only under a real cover. With no real cover yet, the copy
    /// draws as before the fix, byte for byte: `TodayCopyOnly` is that view as it was built
    /// (main f9e01c2). Drawn at a size and place off the pixel grid, so its edges are soft.

    /// The copy-only branch of `CoverArt.body` as built on main f9e01c2 (before CLA-371).
    private struct TodayCopyOnly: View {
        let under: CGImage
        var body: some View {
            ZStack {
                Image(decorative: under, scale: 1).resizable().interpolation(.high).scaledToFill()
            }
            .compositingGroup()
            .transaction(value: Optional<ObjectIdentifier>.none) { $0.animation = CoverArt.softFade }
        }
    }

    /// CTO review of #983: the small copy stays under a real cover only for its fade (`softKept`),
    /// so the strip does not draw two pictures per cover long after the real one came. With no
    /// real cover drawn it always shows.

    /// CTO review of #983: with the small copies on (`softLayer`) and no copy for a cover, a
    /// loaded cover, its reflection and its 1 pt edge draw exactly as before, for the default
    /// and the large picture (the small-to-large change shows the same two end pictures).
}

