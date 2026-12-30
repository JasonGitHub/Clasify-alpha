import Foundation

/// #1491 (log only): what each wheel step did in Artists, Albums and Songs while the letter jump
/// is on, to find why a fast turn goes silent. One play log line per `most` steps, or at the end
/// of a turn (no step for `pause` seconds, or another screen):
/// "list turn: steps 5, moved 4, clicks 4, +new +52 L+48 L+50! L-61".
/// - a step: its direction and the milliseconds since the last step ("new": more than `pause`).
/// - L: the letter shows after the step. "!": the step moved nothing, so it made no click.
///   ".": the silent step between two letters (`LetterThumb.stepsPerLetter`), as designed.
/// - clicks: the steps that moved with the Clicker setting on.
/// Steps that the wheel's own lines count ("wheel up", "haptics turn") and that are not here did
/// not reach the list. Numbers and fixed words only. In memory only, as the play log.
struct ListTurnLog: Sendable {
    static let most = 40
    static let pause = 1.0

    private var parts: [String] = []
    private var moved = 0, clicks = 0
    private var last: Double?

    /// The lines for one action, as `Store.send` saw it. `moved`: the step moved the list.
    mutating func record(_ action: Action, from before: AppState, to after: AppState, moved didMove: Bool, now: Double) -> [String] {
        guard case .wheel(let d) = action, Self.takes(before) else {
            // The turn is over: a tick came later than its pause, or another screen came.
            guard let last, now - last > Self.pause || !Self.takes(after) else { return [] }
            self.last = nil
            return end()
        }
        var out: [String] = []
        let gap = last.map { now - $0 } ?? .infinity
        if gap > Self.pause || parts.count == Self.most { out = end() }
        let time = gap > Self.pause ? "new" : "\(Int((gap * 1000).rounded()))"
        parts.append((after.letterUntil > 0 ? "L" : "") + (d < 0 ? "-" : "+") + time + (didMove ? "" : after.letterUntil > 0 && after.letterSteps != 0 ? "." : "!"))
        moved += didMove ? 1 : 0
        clicks += didMove && after.clicker ? 1 : 0
        last = now
        return out
    }

    private mutating func end() -> [String] {
        guard !parts.isEmpty else { return [] }
        defer { (parts, moved, clicks) = ([], 0, 0) }
        return ["list turn: steps \(parts.count), moved \(moved), clicks \(clicks), " + parts.joined(separator: " ")]
    }

    /// Artists, Albums or Songs with the letter jump on (`AppState.letterList`, with no list made).
    private static func takes(_ s: AppState) -> Bool {
        guard s.features.letterLists else { return false }
        switch s.top.screen {
        case .artists, .albums: return true
        case .tracks(let id): return id == Playlist.songsID || id == Playlist.allSongsID
        default: return false
        }
    }
}
