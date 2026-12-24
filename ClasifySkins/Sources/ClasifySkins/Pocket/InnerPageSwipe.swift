import ClasifyCore
import CoreGraphics

/// One finger on the open album (the mock's `page`, flow.js): a swipe to the left folds the song
/// page back behind the cover under the finger; a tap beside the page closes the album. Sizes are
/// design points (`InnerMeasures`). The reducer decides where a lifted swipe ends (`pageLift`).
struct InnerPageSwipe: Equatable {
    /// Points of finger travel for the whole fold (the mock's `FOLD`).
    static let travel = 400.0
    /// A finger moves this far before it counts as a swipe (or a scroll).
    static let slop = 8.0

    /// The fold when the finger went down.
    let start: Double
    /// The finger went down off the song page (and off the bottom bar).
    let outside: Bool
    /// Where the swipe began to turn the page (its x offset), once it does.
    private(set) var turnedAt: Double?
    /// An upright move on the page: the list scrolls, this finger does nothing more.
    private(set) var dropped = false
    /// On the bottom bar: the bar's own buttons take it.
    let onBar: Bool

    init(start: Double, at point: CGPoint, in m: InnerMeasures) {
        self.start = start
        let page = CGRect(x: m.spine, y: m.pagesTop, width: m.songPage, height: m.pageSide)
        let bar = CGRect(x: m.barLeft, y: m.barTop, width: m.barWidth, height: m.barHeight)
        let line = m.lineTouch  // #1256: the progress line's area reaches below the bar
        let onLine = CGRect(x: line.left, y: line.top, width: line.width, height: line.height).contains(point)
        outside = !page.contains(point) && !bar.contains(point) && !onLine
        onBar = bar.contains(point) || onLine
    }

    /// The finger moved by `dx`, `dy` from where it went down: the fold to show, or nil.
    mutating func move(dx: Double, dy: Double) -> Double? {
        if dropped || onBar { return nil }
        if turnedAt == nil {
            if abs(dy) > Self.slop && abs(dy) > abs(dx) {
                if !outside { dropped = true }
                return nil
            }
            if dx > -Self.slop { return nil }
            turnedAt = dx
        }
        return min(max(start + (dx - (turnedAt ?? dx)) / Self.travel, 0), 1)
    }

    /// The finger lifted, moving `speed` points a second to the right: what to send.
    func lift(speed: Double) -> Action? {
        if turnedAt != nil { return .pageLift(velocity: speed / Self.travel) }
        return outside && !dropped ? .albumClose : nil
    }
}
