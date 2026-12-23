import ClasifyCore
import CoreGraphics
import Testing

@testable import ClasifySkins

/// Plan part 10: the finger on the closed album strip, in design points.
@Suite struct InnerStripFingerTests {
    let duo = InnerLayout(width: 951, height: 669)
    let side = InnerLayout(width: 956, height: 440)

    @Test func aTapOnTheMiddleCoverSendsItsIndexSoItOpens() throws {
        let m = duo.measures
        let finger = try #require(InnerStripFinger(at: CGPoint(x: m.center, y: m.top + m.side / 2), in: m, place: 4, count: 9, layout: duo))
        #expect(finger.lift(speed: 0, count: 9, layout: duo) == [.flowDrag(travel: 0), .flowTap(index: 4)])
        // Near the middle cover's edge, where the first side cover lies behind it: the middle one.
        #expect(InnerStripFinger.cover(atX: m.center + m.side / 2 - 10, y: m.top + 20, place: 4, count: 9, layout: duo) == 4)
    }

    @Test func aTapOnASideCoverSendsThatCover() {
        let m = duo.measures, y = m.top + m.side / 2
        #expect(InnerStripFinger.cover(atX: m.center + m.first, y: y, place: 4, count: 9, layout: duo) == 5)
        #expect(InnerStripFinger.cover(atX: m.center - m.first, y: y, place: 4, count: 9, layout: duo) == 3)
        // Past the first album there is no cover on its left.
        #expect(InnerStripFinger.cover(atX: m.center - m.first, y: y, place: 0, count: 9, layout: duo) == nil)
    }

    @Test func aTapUnderTheCoversOrOnTheBarIsNotTheStrips() {
        let m = duo.measures
        #expect(InnerStripFinger.cover(atX: m.center, y: m.top + m.side + 30, place: 4, count: 9, layout: duo) == nil)
        #expect(InnerStripFinger(at: CGPoint(x: m.center, y: m.barTop + 10), in: m) == nil)
        #expect(InnerStripFinger(at: CGPoint(x: m.center, y: m.barTop - 10), in: m) != nil)
    }

    /// #1248: the strip moves from the first point, and the cover under the finger moves with it.
    @Test func aDragMovesTheStripInCoversAndTheLiftGlides() throws {
        let m = duo.measures
        var finger = try #require(InnerStripFinger(at: CGPoint(x: m.center, y: m.top + 40), in: m, place: 5, count: 9, layout: duo))
        #expect(finger.under == 5)
        let small = finger.move(dx: -5, dy: 3)
        #expect(small < 0 && !finger.moved)  // it moves, and is still a tap
        let one = finger.move(dx: -m.first, dy: 3)
        #expect(one == -1 && finger.moved)  // one place to the left: the next album
        let back = finger.move(dx: -2, dy: 0)
        #expect(back == InnerStripPhysics.travel(forFinger: -2, start: 5, under: 5, in: m))  // once moving, every move counts
        _ = finger.move(dx: -2 * m.first, dy: 0)
        // The lift at the finger's slope there (past one place: `first` points a place).
        #expect(finger.lift(speed: -2 * m.first, count: 9, layout: duo) == [.flowLift(velocity: 2)])
    }

    /// Codex on #1250: under Reduce Motion the store's place is not the one shown; each travel
    /// carries the gap, so the store's drag starts from the place shown.
    @Test func underReduceMotionEachTravelCarriesTheHiddenGlide() throws {
        let m = duo.measures
        var finger = try #require(InnerStripFinger(at: CGPoint(x: m.center, y: m.top + m.side / 2), in: m, place: 4, count: 9,
                                                   layout: duo, storePlace: 3.4))
        #expect(abs(finger.move(dx: 0, dy: 0) + 0.6) < 1e-12)
        let travel = InnerStripPhysics.travel(forFinger: -20, start: 4, under: 4, in: m)
        #expect(abs(finger.move(dx: -20, dy: 0) - (travel - 0.6)) < 1e-12)
        var still = try #require(InnerStripFinger(at: CGPoint(x: m.center, y: m.top + m.side + 30), in: m, place: 4, count: 9,
                                                  layout: duo, storePlace: 3.4))
        _ = still.move(dx: 3, dy: 0)
        let lift = still.lift(speed: 0, count: 9, layout: duo)
        #expect(lift.count == 2 && lift.last == .flowLift(velocity: 0))
        if case .flowDrag(let t)? = lift.first { #expect(abs(t + 0.6) < 1e-12) } else { Issue.record("no drag first") }
    }

    /// #1248 (CTO condition b): a tap that moved under 8 points puts the strip back where it was.
    @Test func aTapThatMovedALittleLeavesTheStripWhereItWas() throws {
        let m = duo.measures
        var middle = try #require(InnerStripFinger(at: CGPoint(x: m.center, y: m.top + m.side / 2), in: m, place: 4, count: 9, layout: duo))
        _ = middle.move(dx: -5, dy: 2)
        #expect(!middle.moved && middle.lift(speed: -300, count: 9, layout: duo) == [.flowDrag(travel: 0), .flowTap(index: 4)])
        var beside = try #require(InnerStripFinger(at: CGPoint(x: m.center, y: m.top + m.side + 30), in: m, place: 4, count: 9, layout: duo))
        _ = beside.move(dx: 6, dy: 0)
        #expect(beside.lift(speed: 200, count: 9, layout: duo) == [.flowDrag(travel: 0), .flowLift(velocity: 0)])
    }

    @Test func aPhoneOnItsSideUsesTheSideSizes() throws {
        let m = side.measures
        #expect(m.pointsPerCover == 120)
        let finger = try #require(InnerStripFinger(at: CGPoint(x: m.center, y: m.top + m.side / 2), in: m, place: 2, count: 5, layout: side))
        #expect(finger.lift(speed: 0, count: 5, layout: side) == [.flowDrag(travel: 0), .flowTap(index: 2)])
        #expect(InnerStripFinger.cover(atX: m.center + m.first, y: m.top + m.side / 2, place: 2, count: 5, layout: side) == 3)
    }
}
