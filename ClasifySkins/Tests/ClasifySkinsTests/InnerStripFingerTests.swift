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
        let finger = try #require(InnerStripFinger(at: CGPoint(x: m.center, y: m.top + m.side / 2), in: m))
        #expect(finger.lift(speed: 0, place: 4, count: 9, layout: duo) == .flowTap(index: 4))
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

    @Test func aDragMovesTheStripInCoversAndTheLiftGlides() throws {
        let m = duo.measures
        var finger = try #require(InnerStripFinger(at: CGPoint(x: m.center, y: m.top + 40), in: m))
        let small = finger.move(dx: -5, dy: 3)
        #expect(small == nil)  // still a tap
        let one = finger.move(dx: -m.pointsPerCover, dy: 3)
        #expect(one == -1)  // one cover to the left: the next album
        let back = finger.move(dx: -2, dy: 0)
        #expect(back == -2 / m.pointsPerCover)  // once moving, every move counts
        #expect(finger.lift(speed: -2 * m.pointsPerCover, place: 5, count: 9, layout: duo) == .flowLift(velocity: 2))
    }

    @Test func aPhoneOnItsSideUsesTheSideSizes() throws {
        let m = side.measures
        #expect(m.pointsPerCover == 120)
        let finger = try #require(InnerStripFinger(at: CGPoint(x: m.center, y: m.top + m.side / 2), in: m))
        #expect(finger.lift(speed: 0, place: 2, count: 5, layout: side) == .flowTap(index: 2))
        #expect(InnerStripFinger.cover(atX: m.center + m.first, y: m.top + m.side / 2, place: 2, count: 5, layout: side) == 3)
    }
}
