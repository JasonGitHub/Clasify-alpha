import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1252 (Jason's BUILD OK 00:16 JST 12-24): the shared roll (`RollLines`, `RollSchedule`) on a
/// fake clock. Now Playing's rule: the long lines take turns, title first; wait 1.5 s, once at 28
/// points a second over the line and a 28 point gap, rest 8 s. The clock runs only in a move.
@Suite struct RollLinesTests {
    /// A long title (400 in 258) and a long second line (230 in 174).
    static let widths: [Double] = [400, 230], rooms: [Double] = [258, 174]
    static let interval = 1.0 / 120
    static var titleMove: Double { Labels.nowScrollSeconds(width: 400) }  // (400 + 28) / 28
    static var lineMove: Double { Labels.nowScrollSeconds(width: 230) }
    static var titleTurn: Double { Labels.nowTurn(width: 400) }
    static var cycle: Double { titleTurn + Labels.nowTurn(width: 230) }

    func shifts(_ t: Double?, widths: [Double] = widths, rooms: [Double] = rooms) -> [Double?] {
        RollSchedule.shifts(widths: widths, rooms: rooms, at: t)
    }

    @Test func theTimingIsNowPlayings() {
        #expect(Labels.nowHold == 1.5 && Labels.nowRest == 8 && RollSchedule.gap == 28)
        #expect(abs(Self.titleMove - 428.0 / 28) < 1e-9)
        // Each line has its own room: 230 is long in 174, though it would fit Now Playing's 258.
        #expect(Labels.nowScroll(widths: Self.widths, rooms: Self.rooms, at: 0) == Labels.NowScroll(line: 0, shift: 0))
        #expect(Labels.nowScroll(widths: [200, 150], rooms: Self.rooms, at: 3) == nil)
    }

    @Test func theLongLinesTakeTurnsTitleFirst() {
        // The title waits 1.5 s, both lines at the left.
        #expect(shifts(0) == [0, 0] && shifts(1.49) == [0, 0])
        // Half its move: the title is half a copy (text and gap) on; the second line still waits.
        let half = shifts(1.5 + Self.titleMove / 2)
        #expect(abs((half[0] ?? -1) - 0.5) < 1e-9 && half[1] == 0)
        // At 28 points a second: 2 s into the move, 56 of the title's 428.
        #expect(abs((shifts(3.5)[0] ?? -1) * 428 - 56) < 1e-9)
        // Its rest: back at the left (one whole copy on looks the same as none).
        #expect(shifts(1.5 + Self.titleMove + 0.01) == [0, 0])
        // Then the second line's turn: wait 1.5 s, then it moves and the title stays.
        let t = Self.titleTurn
        #expect(shifts(t + 1.4) == [0, 0])
        let second = shifts(t + 1.5 + Self.lineMove / 4)
        #expect(second[0] == 0 && abs((second[1] ?? -1) - 0.25) < 1e-9)
        // After both turns, the title again.
        #expect(abs((shifts(Self.cycle + 1.5 + Self.titleMove / 2)[0] ?? -1) - 0.5) < 1e-9)
    }

    @Test func aLineThatFitsNeverMovesAndOnlyTheLongOneTakesTurns() {
        // The title fits: only the second line rolls, from the start.
        let s = shifts(1.5 + Self.lineMove / 2, widths: [200, 230])
        #expect(s[0] == nil && abs((s[1] ?? -1) - 0.5) < 1e-9)
        // Both fit: no shift and no clock.
        #expect(shifts(5, widths: [200, 150]) == [nil, nil])
        #expect(RollSchedule.after(5, widths: [200, 150], rooms: Self.rooms, interval: Self.interval) == nil)
    }

    @Test func reduceMotionLeavesTheLongLinesAtTheLeftWithTheFade() {
        // No time (Reduce Motion): a long line is at 0, cut with the fade; a short one plain.
        #expect(shifts(nil) == [0, 0])
        #expect(shifts(nil, widths: [400, 150]) == [0, nil])
    }

    @Test func theClockWakesOnlyForAMove() {
        let w = Self.widths, r = Self.rooms, i = Self.interval
        func after(_ t: Double) -> Double? { RollSchedule.after(t, widths: w, rooms: r, interval: i) }
        // In the wait: the next draw is the move's start.
        #expect(after(0) == 1.5)
        // In the move: one step on, never past the move's end.
        #expect(abs((after(2)! - 2) - i) < 1e-9)
        let end = 1.5 + Self.titleMove
        #expect(abs(after(end - i / 2)! - end) < 1e-9)
        // At the move's end and in the rest: the second line's move start.
        #expect(abs(after(end)! - (Self.titleTurn + 1.5)) < 1e-9)
        #expect(abs(after(end + 4)! - (Self.titleTurn + 1.5)) < 1e-9)
        // After the second line's move: the title's next move, a cycle on.
        let lineEnd = Self.titleTurn + 1.5 + Self.lineMove
        #expect(abs(after(lineEnd)! - (Self.cycle + 1.5)) < 1e-9)
    }

    @Test func theScheduleDrawsNothingInTheWaitsAndRests() {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        let schedule = RollSchedule(start: start, widths: Self.widths, rooms: Self.rooms, interval: Self.interval, paused: false)
        var times: [Double] = []
        for date in schedule.entries(from: start, mode: .normal) {
            let t = date.timeIntervalSince(start)
            if t > Self.cycle + 2 { break }
            times.append(t)
        }
        // Draws only at 0, in the moves (with their ends) and at the next cycle's first move.
        let titleEnd = 1.5 + Self.titleMove, lineStart = Self.titleTurn + 1.5, lineEnd = lineStart + Self.lineMove
        let idle = times.filter { t in
            !(t == 0 || (t >= 1.5 - 1e-9 && t <= titleEnd + 1e-9) || (t >= lineStart - 1e-9 && t <= lineEnd + 1e-9)
              || t >= Self.cycle + 1.5 - 1e-9)
        }
        #expect(idle.isEmpty, "draws in a wait or a rest: \(idle.prefix(5))")
        // The moves are drawn at the interval: about 120 a second.
        let moving = times.filter { $0 >= 1.5 && $0 <= titleEnd }.count
        #expect(abs(Double(moving) - Self.titleMove * 120) <= 2, "\(moving) draws in the title's move")
        // The 8 s rest after the title: no draw at all inside it.
        #expect(!times.contains { $0 > titleEnd + 1e-6 && $0 < lineStart - 1e-6 })
        // Paused (no long line, Reduce Motion, a fixed time): one draw, then none.
        let still = RollSchedule(start: start, widths: Self.widths, rooms: Self.rooms, interval: Self.interval, paused: true)
        #expect(Array(still.entries(from: start, mode: .normal)) == [start])
    }

    @Test @MainActor func aLongLineIsCutAtItsRoomAndATextLineMeasures() throws {
        // The text form and the content form draw the same; a long line ends at its room.
        let text = Text(String(repeating: "Long words ", count: 6)).font(.system(size: 13, weight: .medium))
        let width = RollSchedule.width(String(repeating: "Long words ", count: 6), size: 13, weight: .medium)
        #expect(width > 174)
        for view in [AnyView(RollLine(text: text, shift: 0)), AnyView(RollLine(shift: 0) { text })] {
            let renderer = ImageRenderer(content: view.foregroundStyle(Color.white).frame(width: 174, height: 18).background(Color.black))
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            #expect(image.width == 348 && image.height == 36)
        }
    }
}
