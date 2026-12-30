import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Designer 2's MATCH on 2f7dcbb (#1211), the gaps against the mock, each as a pixel test; and
/// the pictures asked for: the open album with a many-coloured cover, and a film of the open.
@Suite @MainActor struct InnerSleeveMatchTests {
    let shots = InnerAlbumScreenSnapshotTests()
    let m = InnerMeasures.duo

    /// The brightest white in the song titles' column (`spine + 56` to `+ 200`), between `top`
    /// and `bottom`: the numbers and times are left out.
    func titleLight(_ b: NSBitmapImageRep, _ top: Double, _ bottom: Double) -> Int {
        var most = 0
        for y in stride(from: top, to: bottom, by: 1) {
            for x in stride(from: m.spine + 56, to: m.spine + 200, by: 1) {
                let c = shots.rgb(b, x, y)
                most = max(most, min(c.r, c.g, c.b))
            }
        }
        return most
    }

    /// A. The mock's `#list` mask: the list fades out over its last 36 points. Row 8 lies in
    /// them; the same part of its title is dimmer than in row 2.

    /// B. On the open cover only the spine shade shows (the mock's `#face::after`: black .34 at
    /// the spine, .08 at 40 % of 34 points, none at 34), the same from top to bottom. The song
    /// page's shadow lies behind both pages. The shade's strength is read against the same
    /// picture's cover 45 points from the spine, in the picture's own color space, where it is
    /// blended (4d162ff: through sRGB the ratios bent by about 0.02).

    /// C. Half way open, the side covers fade out as one picture: where they lie over each other,
    /// the one in front hides the one behind, as when they are solid.

    /// The ink of row `row`'s time, in points of full ink: how much brighter than the row's own
    /// background its pixels are, over the most the time's white 60 % can add there (a lit row's
    /// lighter background leaves less room, a5c0573: 11128 over 13241 for the same font).
    func timeInk(_ b: NSBitmapImageRep, row: Int) -> Double {
        let top = m.pagesTop + 92 + 2 + Double(row) * 44
        let c0 = shots.rgb(b, m.spine + 370, top + 22), ground = min(c0.r, c0.g, c0.b)
        let full = 0.6 * Double(255 - ground)
        var ink = 0.0
        for y in stride(from: top + 12, to: top + 32, by: 1) {
            for x in stride(from: m.spine + 385, to: m.spine + 430, by: 1) {
                let c = shots.rgb(b, x, y)
                ink += Double(max(0, min(c.r, c.g, c.b) - ground)) / full
            }
        }
        return ink
    }

    /// D. The mock's playing row is bold, its time too (`font-weight: 700`, inherited); the other
    /// rows' numbers and times are medium (500, inherited).

    /// The open album with the many-coloured cover (the cover only; its page colour is not judged yet).

    /// A film of the open (and, played back, the close): the fold in steps of 0.1.
}
