import ClasifyCore
import Foundation

/// The finger on the closed album strip (plan part 10): a drag moves the strip (`.flowDrag`, in
/// covers from the finger down), a lift lets it glide (`.flowLift`, covers a second toward the
/// last), and a tap with no move sends the cover under it (`.flowTap`: a side cover comes to the
/// middle, the middle one opens). All in design points (`InnerMeasures`); the store decides.
/// #1248 (Jason: "it doesn't follow your finger"): the cover under the finger stays under it
/// (`InnerStripPhysics.travel`), from the first point, as on the front Cover Flow.
struct InnerStripFinger: Equatable {
    /// A finger that moves less than this is a tap.
    static let slop = 8.0
    let start: CGPoint
    let measures: InnerMeasures
    /// The strip's place when the finger came down, and the cover the finger holds.
    let place: Double, under: Int
    private(set) var moved = false
    /// The last travel sent, in covers.
    private(set) var travel = 0.0
    /// The store's place less `place`, in covers: under Reduce Motion the screen shows the
    /// middle album while the store's glide still runs (Codex on #1250). Each travel sent adds
    /// it, so the store's drag starts from the place shown.
    let hidden: Double

    /// Nil: the finger came down on the bottom bar or under it, which keeps its own buttons.
    /// `place`: the strip's place now; the finger holds the cover under it (`cover(atX:)`), or the
    /// one nearest the place.
    /// `storePlace`: where the store's drag will start (`InnerStripPhysics.unGiven` of its place
    /// now), when that is not `place`.
    init?(at start: CGPoint, in measures: InnerMeasures, place: Double = 0, count: Int = 1, layout: InnerLayout? = nil,
          storePlace: Double? = nil) {
        guard Double(start.y) < measures.barTop else { return nil }
        self.start = start
        self.measures = measures
        self.place = place
        hidden = storePlace.map { $0 - place } ?? 0
        let nearest = Int(min(max(place, 0), Double(max(count - 1, 0))).rounded())
        let touched = layout.flatMap { Self.cover(atX: Double(start.x), y: Double(start.y), place: place, count: count, layout: $0) }
        under = touched ?? nearest
    }

    /// The strip's travel in covers for a finger moved by (`dx`, `dy`), from the first point. A
    /// move under `slop` is still a tap (`moved` stays false).
    mutating func move(dx: Double, dy: Double) -> Double {
        if !moved && (dx * dx + dy * dy).squareRoot() >= Self.slop { moved = true }
        travel = InnerStripPhysics.travel(forFinger: dx, start: place, under: under, in: measures)
        return travel + hidden
    }

    /// The actions for the lift: a glide at the finger's `speed` (points a second, + right), or
    /// the tap on the cover under the finger where it came down. A tap first puts the strip
    /// back where the finger found it (`.flowDrag(travel: hidden)`), so a move under `slop` leaves no
    /// shift; a tap beside the covers then ends the touch with no glide (`.flowLift(velocity: 0)`
    /// on a strip at rest).
    func lift(speed: Double, count: Int, layout: InnerLayout) -> [Action] {
        if moved {
            return [.flowLift(velocity: InnerStripPhysics.velocity(forFinger: speed, start: self.place, under: under,
                                                                    travel: travel, in: measures))]
        }
        let tap = Self.cover(atX: Double(start.x), y: Double(start.y), place: self.place, count: count, layout: layout)
        return [.flowDrag(travel: hidden), tap.map { Action.flowTap(index: $0) } ?? .flowLift(velocity: 0)]
    }

    /// The cover drawn on top at design point (`x`, `y`) with the strip at `place`: the covers as
    /// `InnerLayout.covers` draws them, each at least 44 points wide (the touch rule).
    static func cover(atX x: Double, y: Double, place: Double, count: Int, layout: InnerLayout) -> Int? {
        let m = layout.measures, pad = max(0, (44 / layout.scale - m.side) / 2)
        guard y >= m.top - pad, y <= m.top + m.side + pad else { return nil }
        let under = layout.covers(count: count, place: place).filter { c in
            let half = max(22 / layout.scale, m.side / 2 * abs(cos(c.pose.angle * .pi / 180)) * c.pose.scale)
            return abs(x - (m.center + c.pose.x)) <= half
        }
        return under.last?.index  // back to front: the last one is on top
    }
}
