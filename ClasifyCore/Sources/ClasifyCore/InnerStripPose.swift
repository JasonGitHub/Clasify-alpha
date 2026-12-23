import Foundation

/// #1170 (Jason "Okay, I love it. Let's send this to build." 01:07 JST 12-23): the album strip on
/// the iPhone Duo's inner display, held wide (951 x 669 pt). Where each cover sits for a place
/// of the strip, as Designer 2's mock draws it (`design-review/iphone-cx/duo/inner-build/mock/flow.js`,
/// the second phone, `DEEP: 22`). Plain math in points and degrees, so it is tested on Linux;
/// the skin only draws it. Place 0 is the first album; a place between two whole numbers is a
/// strip between two covers.
public enum InnerStripPose {
    /// The middle cover's side and top, and the fold's x (the screen's center). Top 92: the
    /// spacing of Jason's build OK 01:18 JST 12-23 (was 78).
    public static let side = InnerMeasures.duo.side, top = InnerMeasures.duo.top, center = InnerMeasures.duo.center
    /// The title's line top, this far under the cover; the subtitle's, this far under the
    /// title's line (33 high). Spacing of 01:18 JST 12-23.
    public static let titleGap = InnerMeasures.duo.titleGap, titleLine = InnerMeasures.duo.titleLine,
        subtitleGap = InnerMeasures.duo.subtitleGap
    /// The first side cover's center, from the middle; each one after it, this much more.
    public static let first = InnerMeasures.duo.first, step = InnerMeasures.duo.step
    /// The first side cover's depth (points back), then this much more for each one after it.
    public static let depth = InnerMeasures.duo.depth, deeper = InnerMeasures.duo.deeper
    /// The side covers' turn, in degrees.
    public static let turn = 65.0
    /// The perspective's distance (the mock's `perspective(1400px)`).
    public static let perspective = 1400.0
    /// Covers this far from the place, or nearer, are drawn: 5 on each side and the next one coming in.
    public static let seen = InnerMeasures.duo.seen
    /// An open album pushes the side covers this far out, and they fade.
    public static let openPush = 300.0

    /// One cover's pose.
    public struct Cover: Equatable, Sendable {
        /// The cover's center, from the screen's center (+ right).
        public var x: Double
        /// Points back (+ = further away).
        public var back: Double
        /// The turn about its upright center line, in degrees, as CSS `rotateY`: + moves its right
        /// edge away. The covers on the right have -, the ones on the left +.
        public var angle: Double
        /// Drawn in front of the covers with a lower order.
        public var order: Int
        public var opacity: Double
        /// Black over the cover: 0.2 on the first side cover, 0.1 more on each one after it, at most 0.64.
        public var dark: Double
        /// The shade where the cover in front lies over it, 0 on the middle and the first side cover.
        public var shade: Double
        /// +1: the shade is dark on the cover's left edge (a cover on the right, toward the middle);
        /// -1: on its right edge (a cover on the left).
        public var shadeSide: Double
        /// The cover's light edge line: weaker on the covers behind the first.
        public var edge: Double
        /// The perspective scale of its depth: `perspective / (perspective + back)`.
        public var scale: Double { InnerStripPose.perspective / (InnerStripPose.perspective + back) }
    }

    /// The pose of cover `index` with the strip at `place`, the album `open` (0 = closed, 1 = open),
    /// in the sizes `m` (#1184: `.side` on a phone on its side). Nil: not drawn.
    public static func cover(_ index: Int, place: Double, open: Double = 0, in m: InnerMeasures = .duo) -> Cover? {
        let d = Double(index) - place, a = abs(d)
        let s: Double = d > 0 ? 1 : d < 0 ? -1 : 0
        if a > m.seen || open > 0.999 { return nil }
        let k = min(a, 1), f = max(0, a - 1)
        // No jerk where a cover joins the stack; each cover further out sits a little deeper and darker.
        let near = m.first * (0.6 * k + 1.8 * k * k - 1.4 * k * k * k) + m.step * (k * k * k - k * k)
        let x = s * (a > 1 ? m.first + f * m.step : near) + s * openPush * open
        let back = m.depth * k * k * (3 - 2 * k) + m.deeper * f
        return Cover(
            x: x, back: back, angle: -s * turn * sin(k * .pi / 2),
            order: 200 - Int((a * 20).rounded()),
            opacity: a < 0.5 ? 1 : sideOpacity(open: open),
            dark: 0.2 * k + min(m.darkCap, m.dim * f),
            shade: min(1, f), shadeSide: s == 0 ? 1 : s,
            edge: 1 - 0.6 * min(1, f))
    }

    /// The side covers' opacity as the album opens (`open` 0 to 1): gone at two thirds.
    public static func sideOpacity(open: Double) -> Double { max(0, 1 - 1.5 * open) }

    /// The covers to draw at `place`, back to front.
    public static func covers(count: Int, place: Double, open: Double = 0, in m: InnerMeasures = .duo) -> [(index: Int, pose: Cover)] {
        guard count > 0 else { return [] }
        let lo = max(0, Int((place - m.seen).rounded(.up))), hi = min(count - 1, Int((place + m.seen).rounded(.down)))
        guard lo <= hi else { return [] }
        return (lo...hi).compactMap { i in cover(i, place: place, open: open, in: m).map { (index: i, pose: $0) } }
            .sorted { ($0.pose.order, $0.index) < ($1.pose.order, $1.index) }
    }

    /// The background: the album under `place` and the next one, with the next one's share
    /// (it fades in during a swipe). The place is held between the ends first.
    public static func background(place: Double, count: Int) -> (album: Int, next: Int, share: Double)? {
        guard count > 0 else { return nil }
        let q = min(max(place, 0), Double(count - 1))
        let lo = Int(q.rounded(.down))
        return (lo, min(lo + 1, count - 1), q - Double(lo))
    }

    /// The title and artist under the middle cover: the album nearest to `place`, how much it
    /// shows (it fades out half way to the next cover and as the album opens), and its shift.
    public static func title(place: Double, count: Int, open: Double = 0) -> (album: Int, opacity: Double, x: Double)? {
        guard count > 0 else { return nil }
        let c = Int(min(max(place, 0), Double(count - 1)).rounded())
        let off = Double(c) - place
        return (c, max(0, 1 - 3 * open) * (1 - min(1, abs(off) * 2)), off * 90)
    }
}
