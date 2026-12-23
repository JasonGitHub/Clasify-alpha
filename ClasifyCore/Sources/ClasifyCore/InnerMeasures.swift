import Foundation

/// #1184 (Jason's BUILD OK 02:40 JST 12-23): the touch album screen's sizes, in one place for
/// both windows it shows in: the iPhone Duo's inner display held wide (`duo`, 951 x 669 pt,
/// design-review/iphone-cx/duo/inner-build/spec.md) and an iPhone on its side (`side`, drawn for
/// the 17 Pro Max at 956 x 440 pt, design-review/iphone-cx/sideways/spec.md, mock `LOOK`).
/// Design points: `InnerLayout` scales them to the window.
public struct InnerMeasures: Equatable, Sendable {
    /// The design's window.
    public var width: Double, height: Double
    /// The middle cover's side and top, and the strip's center x.
    public var side: Double, top: Double, center: Double
    /// Title and artist: font sizes and line heights; the title's line top this far under the
    /// cover, the artist's this far under the title's line.
    public var titleSize: Double, titleLine: Double, artistSize: Double, artistLine: Double
    public var titleGap: Double, subtitleGap: Double
    /// The first side cover's center from the middle; each one after it, this much more.
    public var first: Double, step: Double
    /// The first side cover's depth; this much more for each one after it.
    public var depth: Double, deeper: Double
    /// Black over the side covers past the first: `dim` more each, at most `darkCap` (plus the first's 0.2).
    public var dim: Double, darkCap: Double
    /// Covers this far from the place, or nearer, are drawn.
    public var seen: Double
    /// The strip fades out at both sides between these shares of the window's width (the outer
    /// one clear). Nil: no fade.
    public var fade: Fade?
    /// The open album: the cover page's side, the song page's width, the pages' left x, their
    /// top, and the spine's x.
    public var pageSide: Double, songPage: Double, pagesLeft: Double, pagesTop: Double, spine: Double
    /// Song rows: height and text size.
    public var row: Double, rowText: Double
    /// The bottom bar: width, height, left x, top y, corner radius, and its cover's side.
    public var barWidth: Double, barHeight: Double, barLeft: Double, barTop: Double, barRadius: Double, barCover: Double
    /// The bar's song line (the song and the artist on one line, 20 high) and its progress row
    /// (16 high): their tops from the bar's top and their widths. Both start 12 after the cover.
    public var barSongTop: Double, barSongWidth: Double, barRowTop: Double, barRowWidth: Double
    /// Finger travel, in design points, for one cover of the strip and for the whole fold of the
    /// song page. On a scaled window the finger's points are divided by the scale first, so it
    /// moves a cover the same share of the cover step at every size.
    public var pointsPerCover: Double, pointsPerFold: Double

    /// The fade's two shares of the window's width: clear at the edge up to `clear`, full from `full` on.
    public struct Fade: Equatable, Sendable {
        public var clear: Double, full: Double
    }

    /// The iPhone Duo inner display held wide (#1170, spacing of 01:18 JST 12-23).
    public static let duo = InnerMeasures(
        width: 951, height: 669, side: 340, top: 92, center: 475.5,
        titleSize: 27, titleLine: 33, artistSize: 17, artistLine: 23, titleGap: 30, subtitleGap: 7,
        first: 250, step: 44, depth: 180, deeper: 22, dim: 0.1, darkCap: 0.44, seen: 6, fade: nil,
        pageSide: 450, songPage: 450, pagesLeft: 25.5, pagesTop: 58, spine: 475.5,
        row: 44, rowText: 16, barWidth: 600, barHeight: 64, barLeft: 175.5, barTop: 572, barRadius: 20, barCover: 44,
        barSongTop: 12, barSongWidth: 366, barRowTop: 36, barRowWidth: 366,  // duo/line-bar spec (#1255)
        pointsPerCover: 165, pointsPerFold: 400)

    /// An iPhone on its side, drawn for the 17 Pro Max (sideways spec and mock `LOOK`).
    public static let side = InnerMeasures(
        width: 956, height: 440, side: 236, top: 28, center: 478,
        titleSize: 23, titleLine: 28, artistSize: 15, artistLine: 20, titleGap: 17, subtitleGap: 3,
        first: 176, step: 38, depth: 125, deeper: 15, dim: 0.06, darkCap: 0.5, seen: 8, fade: Fade(clear: 0.065, full: 0.14),
        pageSide: 300, songPage: 300, pagesLeft: 178, pagesTop: 26, spine: 478,  // two squares (BUILD OK 15:54 JST 12-23)
        row: 44, rowText: 15, barWidth: 600, barHeight: 56, barLeft: 178, barTop: 354, barRadius: 18, barCover: 38,
        barSongTop: 8, barSongWidth: 372, barRowTop: 32, barRowWidth: 374,
        pointsPerCover: 120, pointsPerFold: 400)

    /// A window this high or higher is the Duo's inner display; lower ones are phones on their side.
    public static let duoMinHeight = 600.0

    /// Where the bar's song line and progress row start, from the bar's left: after the 10 point
    /// padding, the cover and a 12 point gap.
    public var barWordsLeft: Double { 10 + barCover + 12 }

    /// #1256: the touch area of the bar's progress line, in the window's design points: the row
    /// and 10 points beside it, 44 high from 12 above it (spec drag-line.md: the side 394 x 44 at
    /// x 228, y 374; the Duo 386 x 44 at x 231.5, y 596).
    public var lineTouch: (left: Double, top: Double, width: Double, height: Double) {
        (barLeft + barWordsLeft - 10, barTop + barRowTop - 12, barRowWidth + 20, 44)
    }
}

/// The album screen in one window: its measures, the scale from design points to the window's
/// points, and how much of the design's width shows.
public struct InnerLayout: Equatable, Sendable {
    public var measures: InnerMeasures
    /// Window points per design point (1 on the Duo and the 17 Pro Max).
    public var scale: Double
    /// The window's width in design points; the design is centered in it.
    public var shownWidth: Double

    /// The Duo's own sizes; a phone on its side: the side sizes scaled by its height / 440,
    /// centered (sideways spec "Other iPhones").
    public init(width: Double, height: Double) {
        if height >= InnerMeasures.duoMinHeight {
            measures = .duo; scale = 1; shownWidth = width
        } else {
            measures = .side
            scale = height > 0 ? height / InnerMeasures.side.height : 1
            shownWidth = width / scale
        }
    }

    /// The fade's cover at design x `x` (0 clear, 1 none), from the shown width's own sides.
    public func fade(atX x: Double) -> Double {
        guard let f = measures.fade else { return 1 }
        let fromEdge = shownWidth / 2 - abs(x - measures.center)
        let clear = f.clear * shownWidth, full = f.full * shownWidth
        return min(max((fromEdge - clear) / (full - clear), 0), 1)
    }

    /// The covers to draw, back to front: the strip's, less those wholly in the clear band of
    /// the fade (a narrow phone, such as the SE, draws fewer side covers).
    public func covers(count: Int, place: Double, open: Double = 0) -> [(index: Int, pose: InnerStripPose.Cover)] {
        InnerStripPose.covers(count: count, place: place, open: open, in: measures).filter { c in
            let half = measures.side / 2 * abs(cos(c.pose.angle * .pi / 180)) * c.pose.scale
            let inner = measures.center + c.pose.x - (c.pose.x > 0 ? half : -half)
            return fade(atX: inner) > 0
        }
    }

    /// Strip places for a finger's travel of `points` window points.
    public func covers(forFinger points: Double) -> Double { points / scale / measures.pointsPerCover }
    /// The song page's fold for a finger's travel of `points` window points.
    public func fold(forFinger points: Double) -> Double { points / scale / measures.pointsPerFold }

    /// A touch area's side in window points: never under 44 (sideways spec: rows at .85 are 37 high).
    public func touch(_ designSide: Double) -> Double { max(44, designSide * scale) }
}
