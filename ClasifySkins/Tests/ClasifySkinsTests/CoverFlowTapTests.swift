import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-332 (Jason, build 94: "When I touch the side album it sometime jumps 2"): a tap on a side
/// cover takes the cover the finger sees. Side covers overlap; the one nearer the middle is drawn
/// on top, and its outer edge is drawn larger (the turn's near edge).
@Suite(.timed) @MainActor struct CoverFlowTapTests {
    /// All phones use the phone measures; they differ only in points per unit (Pro Max, SE).
    static let phones = [440.0, 375.0].map { width -> PocketMeasures in
        var m = PocketMeasures.phone
        m.pointsPerUnit = width * PhoneLook.screenShare / 300
        return m
    }

    @Test func aTapTakesTheCoverDrawnUnderTheFinger() {
        for m in Self.phones {
            // The strip rests on album 10 of 30. Points from the strip's middle.
            func tap(_ dx: Double) -> Int? { CoverFlowStrip.cover(at: dx, pos: 10, count: 30, measures: m) }
            #expect(tap(0) == 10)
            #expect(tap(90) == 11)
            #expect(tap(-90) == 9)
            // The outer part of the first side cover, which is drawn over the second one.
            #expect(tap(120) == 11)
            #expect(tap(-120) == 9)
            // The second side cover where it shows, past the first one's outer edge.
            #expect(tap(140) == 12)
            #expect(tap(-140) == 8)
        }
    }

    /// While the strip moves (a drag, a coast) its place is not whole: the covers are where they
    /// are drawn then.
    @Test func aTapMidMoveTakesTheCoverDrawnThen() {
        for m in Self.phones {
            func tap(_ dx: Double) -> Int? { CoverFlowStrip.cover(at: dx, pos: 10.4, count: 30, measures: m) }
            #expect(tap(-60) == 10)
            #expect(tap(60) == 11)
            #expect(tap(120) == 11)
            #expect(tap(140) == 12)
        }
    }

    /// At the list's ends, a tap where no cover is takes none, never a place outside the list.
    @Test func aTapPastTheEndsTakesNoCover() {
        for m in Self.phones {
            #expect(CoverFlowStrip.cover(at: -60, pos: 0, count: 30, measures: m) == 0)
            #expect(CoverFlowStrip.cover(at: -120, pos: 0, count: 30, measures: m) == nil)
            #expect(CoverFlowStrip.cover(at: 120, pos: 29, count: 30, measures: m) == nil)
            #expect(CoverFlowStrip.cover(at: 120, pos: 0, count: 1, measures: m) == nil)
        }
    }
}
