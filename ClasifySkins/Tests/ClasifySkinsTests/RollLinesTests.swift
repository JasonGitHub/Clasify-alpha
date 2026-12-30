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






    /// A start near 1000 s and one of today (about 8e8 s, where a date keeps about 1e-7 s).

}
