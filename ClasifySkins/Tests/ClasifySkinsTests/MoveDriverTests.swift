import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Move-120 plan 3 (CTO-approved 12-19): screen moves can take their place from the phone's own
/// 120 Hz clock (`MoveDriver`) instead of a SwiftUI animation, which the phone draws at 60 Hz.
@MainActor @Suite struct MoveDriverTests {


    // MARK: - CLA-375: the move starts at SwiftUI's first animated frame

    /// Build 145, pop seq 8: SwiftUI drew its first frame about 40 ms after the state change. A
    /// pending move keeps both sides at their start places until then, and the clock keeps ticking.


    /// The first frame already shows part of the animation: the clock starts that much earlier,
    /// so the slide and SwiftUI's parts are at the same place.

    /// No first frame (no probe, or SwiftUI drew none): the move starts at the first tick
    /// `stall` seconds after its begin, so no screen waits for ever.


    /// Build 151, three fast Backs: pop seq 7's first frame came 18 ms after its begin while
    /// cut pop seq 6's probe animation still ran, and the probe's value said 0.45 of the way.
    /// The clock starts from the time since the begin through the curve (about 0.12), not ahead.

    /// Build 152, a single push: "waited 45 ms, part from value 0.12, from time 0.35". SwiftUI's
    /// animation starts at its first frame, so it draws 0.12 there: the move starts at 0.12, and
    /// every place after it follows from that start, at each 1/240 s (as before build 152).

    /// Build 152 "move start" pairs (place from the probe's value, place from the time): the move
    /// starts at the smaller one. Single moves: the value; after a cut move: the time.

    /// The part stays in 0...1: a first frame after the whole length with a probe part past 1 ends
    /// the move; one before its begin (another clock's time) starts it at 0.





    /// P2: the clocked push uses SwiftUI's own curve type with today's numbers, and it agrees
    /// with the push's curve (`PushTiming.progress`) within 0.25 pt on a Pro Max (430 pt wide)
    /// at every 1/240 s.

    /// CLA-393: the set 158 walk drew a clocked screen at 0.13 while its clock said 0.00 (pop seq
    /// 9): SwiftUI animated `ScreenMove.side`, as it is `Animatable`. The modifier a clocked
    /// whole-screen move draws with is not, so only the clock moves it. Today's way still animates.

    /// P2: the doors' time is linear in the clock, as their SwiftUI animation (`.linear`), and
    /// `DoorsStage` shapes it the same way at every 1/240 s.
}

extension MoveDriverTests {
    static func animatable(_ modifier: Any) -> Bool { modifier is any Animatable }

    static func close(_ a: DoorsStage, _ b: DoorsStage) -> Bool {
        abs(a.open - b.open) < 1e-9 && abs(a.headerY - b.headerY) < 1e-9 && abs(a.names - b.names) < 1e-9
    }
}

@MainActor final class Count {
    var n = 0
}

/// Move-120 plan 3 (CTO 12-19): the no-tick safety, a move cut short, and the no-driver path.
@MainActor @Suite struct MoveDriverSafetyTests {

    /// Codex on #1053: an early end does not move the time ahead, so the next move gets its
    /// whole time.


    /// Build 138 (CTO 12-19): the first pop was cut at 135 ms by a quick second press. Every
    /// screen still ends at its place: the screen that left first ends with its own move, the
    /// one the pop brought in leaves with the second move, and the newest comes home.

    /// With no driver (the Mac, previews, tests) every move uses
    /// today's transitions; Reduce Motion has none, with or without the clock.
}

/// CLA-375 part 2 (build 150, CTO-approved plan cause-2.md): a move begun while another still
/// runs. Places are in points on a 300 pt screen; the list box's right edge on a half screen is
/// 150 pt plus the whole screen's offset.
@MainActor @Suite struct MoveOverlapTests {
    let length = 0.28
    let curve = PocketScreen.curve(.phone)
    let step = 1.0 / 120

    /// The offset in screen widths, as `Push` and `ScreenMove` draw it.
    func offset(_ p: (side: Double, forward: Bool)) -> Double { Push.offset(side: p.side, forward: p.forward) }

    /// SwiftUI's `moving` of a side that came in with a move begun at `start`: in motion until its end.
    func moving(_ t: Double, start: Double) -> Double { t < start + length ? 1 - (t - start) / length * 0.999 : 0 }

    /// Build 150, three fast Backs: pop seq 5 (whole, list to Playlists) begun at 0, pop seq 6
    /// (half to half) at 0.15. The whole screen that came with seq 5 stays and gets seq 6 in its
    /// transition. Its box edge must move exactly as with seq 5 alone: from its place at 0.15
    /// only toward the rest (150 pt), never past it, never back (build 150: 203 -> 382 -> 218,
    /// and a step back up at 131-148 ms).

    /// Two earlier moves: content that came with push seq 4 is cut at 100 ms by push seq 5 and
    /// leaves from where it is drawn, then only toward its end (-1), never past it.

    /// A pop cut by a push: the screen still coming in keeps the pop's way; the one leaving
    /// starts where the pop had drawn it.

    /// #1459: a side keeps the kind (doors or push) of its own move while the next move runs, for
    /// every pair of kinds: a screen that comes in has the move it came with, also when its
    /// transition is made again (`seq` 6), and one that leaves has the first move after it.

    /// No change for a single move: a lone push and a lone pop give today's place at each tick
    /// (`side(progress:)` of the move, the environment's way) for the screen that comes and the
    /// one that goes.

}
