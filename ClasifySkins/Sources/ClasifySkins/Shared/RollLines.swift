import SwiftUI

/// Lines that roll as Now Playing's do (card AA, `Labels.nowScroll`; #1252, Jason's BUILD OK
/// 00:16 JST 12-24): a line wider than its room is cut, its last 22 points fade out, and the long
/// lines take turns, in order: wait 1.5 s, move once at 28 points a second over the line and a 28
/// point gap, then all rest 8 s. A line that fits does not move and has no fade.
///
/// The clock starts when the view appears, so it starts from the left each time it is made (give
/// it an `.id` for that); a change of the words does not restart it. The clock runs only while a
/// line moves: in the wait and the rest it wakes once, at the next move (`RollSchedule`), so the
/// page is not drawn again for nothing. Reduce Motion, or no long line: no clock, only the fade.
/// `content` gets each line's shift: nil when it fits, else the part of one copy it has moved.
struct RollLines<Content: View>: View {
    let widths: [Double]
    let rooms: [Double]
    @ViewBuilder let content: ([Double?]) -> Content
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.reduceMotionOverride) private var reduceMotionOverride  // tests only (CLA-394)
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.scrollInterval) private var scrollInterval
    @State private var start = Date()

    /// The system's Reduce Motion, unless a test sets `reduceMotionOverride` (the CI Mac has it on).
    private var reduceMotion: Bool { PocketScreen.reduceMotion(system: systemReduceMotion, override: reduceMotionOverride) }

    var body: some View {
        let rolls = !reduceMotion && Labels.nowScroll(widths: widths, rooms: rooms, at: 0) != nil
        let schedule = RollSchedule(start: start, widths: widths, rooms: rooms, interval: scrollInterval,
                                    paused: !rolls || fixedTime != nil)
        TimelineView(schedule) { context in
            let t = fixedTime ?? context.date.timeIntervalSince(start)
            content(RollSchedule.shifts(widths: widths, rooms: rooms, at: rolls ? t : nil))
        }
    }
}

/// One line of `RollLines`: its content as it is when it fits (it still fades if a rounding
/// miss makes it wider, and never shows "…"), else two copies 28 apart, moved left by `shift` of
/// one copy, cut at the room's right edge with the 22 point fade. The content is any one-line
/// view (the sideways bar's song and artist on one baseline); `RollLine(text:shift:)` is a text.
struct RollLine<Content: View>: View {
    let shift: Double?
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let shift {
            HStack(spacing: 0) {
                content().padding(.trailing, RollSchedule.gap)
                content().padding(.trailing, RollSchedule.gap).accessibilityHidden(true)
            }
            .lineLimit(1)
            .fixedSize()
            .visualEffect { view, geo in view.offset(x: -shift * geo.size.width / 2) }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)  // minWidth 0: else as wide as both copies
            .clipped()
            .mask { FadeMask() }
        } else {
            ViewThatFits(in: .horizontal) {
                content().lineLimit(1).fixedSize()
                content().lineLimit(1).fixedSize()
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    .clipped()
                    .mask { FadeMask() }
            }
        }
    }
}

extension RollLine where Content == Text {
    init(text: Text, shift: Double?) {
        self.init(shift: shift) { text }
    }
}

/// When `RollLines` draws: at `interval` while a line moves, and once at each move's start and
/// end. Paused: once, now.
struct RollSchedule: TimelineSchedule {
    let start: Date
    let widths: [Double]
    let rooms: [Double]
    let interval: Double
    let paused: Bool

    /// The gap after a copy, as Now Playing's (`Labels.nowScroll` counts it).
    static let gap: CGFloat = 28

    /// A line's width in points, in the system font, as `RollLines` compares it with its room.
    static func width(_ text: String, size: CGFloat, weight: PlatformFont.Weight, tracking: CGFloat = 0) -> Double {
        let font = PlatformFont.systemFont(ofSize: size, weight: weight)
        let words = NSAttributedString(string: text, attributes: [.font: font, .kern: tracking])
        return Double(ceil(words.size().width))
    }

    func entries(from startDate: Date, mode: Mode) -> AnyIterator<Date> {
        // The times are kept as seconds from `start`, not read back from dates: a date today is
        // about 8e8 seconds, so a round trip loses about 1e-7 s and could land just before a
        // move's end again and again (Codex on d353977). Each entry is later than the one before.
        var next: Double? = startDate.timeIntervalSince(start)
        let paused = paused, start = start, widths = widths, rooms = rooms, interval = interval
        return AnyIterator {
            guard let t = next else { return nil }
            next = paused ? nil : Self.after(t, widths: widths, rooms: rooms, interval: interval).map { max($0, t + interval / 8) }
            return start.addingTimeInterval(t)
        }
    }

    /// Each line's shift at `t`: nil for a line that fits; 0 for a long line out of its move, or
    /// at no time (Reduce Motion).
    static func shifts(widths: [Double], rooms: [Double], at t: Double?) -> [Double?] {
        let scroll = t.flatMap { Labels.nowScroll(widths: widths, rooms: rooms, at: $0) }
        return widths.indices.map { i in
            widths[i] > rooms[i] ? (scroll?.line == i ? scroll?.shift ?? 0 : 0) : nil
        }
    }

    /// The next time to draw after `t` (seconds from the start): `interval` on while a line moves
    /// (not past its move's end), else the next move's start. Nil when no line is long.
    static func after(_ t: Double, widths: [Double], rooms: [Double], interval: Double) -> Double? {
        let long = widths.indices.filter { widths[$0] > rooms[$0] }.map { widths[$0] }
        let total = long.reduce(0) { $0 + Labels.nowTurn(width: $1) }
        guard total > 0 else { return nil }
        let cycle = (max(0, t) / total).rounded(.down) * total, m = max(0, t) - cycle
        var offset = 0.0
        for width in long {
            let begin = offset + Labels.nowHold, end = begin + Labels.nowScrollSeconds(width: width)
            if m < begin - 1e-9 { return cycle + begin }
            if m < end - 1e-9 { return cycle + min(m + interval, end) }
            offset += Labels.nowTurn(width: width)
        }
        return cycle + total + Labels.nowHold  // the first long line's next move
    }
}
