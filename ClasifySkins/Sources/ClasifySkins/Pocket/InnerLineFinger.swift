import ClasifyCore
import Foundation

/// #1256 (Jason's BUILD OK 00:31 JST 12-24, spec design-review/iphone-cx/sideways/drag-line.md):
/// one finger on the bar's progress line. Under `slop` points it sends nothing, and its lift is
/// the bar's tap (`.barSongTap`: the playing album). Past it, each move sends the finger's travel
/// in line widths (`.lineDrag`): the store moves the line from the song's place by that share of
/// the song, so the line does not jump to the finger. The lift moves the music once (`.lineLift`);
/// a touch the system cancels moves nothing (`.lineCancel`). Sizes in design points.
struct InnerLineFinger: Equatable {
    /// A finger that moves less than this is a tap.
    static let slop = 4.0
    /// The line's drawn width when the finger came down.
    let lineWidth: Double
    private(set) var moved = false

    init(lineWidth: Double) { self.lineWidth = max(lineWidth, 1) }

    /// The finger moved by (`dx`, `dy`) from where it came down: the action to send, or nil.
    mutating func move(dx: Double, dy: Double) -> Action? {
        if !moved && (dx * dx + dy * dy).squareRoot() < Self.slop { return nil }
        moved = true
        return .lineDrag(fraction: dx / lineWidth)
    }

    /// The finger lifted: the move once, or the tap.
    var lift: Action { moved ? .lineLift : .barSongTap }

    /// The system ended the touch: nothing moves (nil for a tap that never moved).
    var cancel: Action? { moved ? .lineCancel : nil }
}
