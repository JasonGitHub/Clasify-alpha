import Foundation

/// CLA-336 (log only; Jason "3 ok" 15:42 JST 12-15, after "some slow swipes have no taps"):
/// one play log line per finger gesture on the iPhone's Cover Flow, written when its move ends:
/// "flow gesture: travel 0.42, end snap, steps 0, ticks 0, taps 0, cut by 25 ms 0, 0.61 s".
/// - travel: the finger's largest travel in covers (under 0.5 the strip springs back, no step).
/// - end: snap (lift), coast (its last step), tap, caught (a finger stopped the coast) or
///   stopped (another input).
/// - steps: how often the middle cover changed; ticks: the store's `onFlowTick` calls (a click
///   and a tap each); taps: the haptic taps the phone asked for (`Store.flowTapped`); cut: steps
///   with no tick because of the 25 ms cap (`Store.flowTickGap`).
/// - seconds: from the finger down to the end.
/// Counts and numbers only. In memory only, as the play log.
struct FlowGestureLog: Sendable {
    private struct Gesture: Sendable {
        var started: Double
        var travel = 0.0
        var steps = 0, ticks = 0, taps = 0, cut = 0
        /// A lift that snapped with no step: a tap may still follow (the tap and the drag end
        /// together), so the line waits for the next action.
        var snappedAt: Double?
    }

    private var open: Gesture?
    /// The phone's haptic taps since the last `record` (it asks during `onFlowTick`).
    private var newTaps = 0

    /// The phone asked the Taptic Engine for a flow step's tap.
    mutating func tapped() { newTaps += 1 }

    /// The lines for one action, as `Store.send` saw it: `moved` the middle cover changed,
    /// `ticked` the store sent `onFlowTick` for it.
    mutating func record(_ action: Action, from before: AppState, to after: AppState, moved: Bool, ticked: Bool,
                         now: Double) -> [String] {
        let taps = newTaps
        newTaps = 0
        var out: [String] = []
        // A snap with no step ends here, unless this is the tap it was part of.
        if let g = open, let at = g.snappedAt {
            if case .flowTap = action { open?.snappedAt = nil } else { out.append(Self.line(g, end: "snap", at: at)); open = nil }
        }
        guard action.isFlow || open != nil else { return out }
        func count() {
            open?.steps += moved ? 1 : 0
            open?.ticks += ticked ? 1 : 0
            open?.cut += moved && !ticked ? 1 : 0
            open?.taps += taps
        }
        func end(_ kind: String) {
            if let g = open { out.append(Self.line(g, end: kind, at: now)) }
            open = nil
        }
        switch action {
        case .flowDrag(let travel):
            if case .coast? = before.flowGesture { end("caught") }
            if open == nil { open = Gesture(started: now) }
            let most = max(open?.travel ?? 0, abs(travel))
            open?.travel = most
            count()
        case .flowLift:
            count()
            if after.flowGesture == nil {
                if open?.steps == 0 { open?.snappedAt = now } else { end("snap") }
            }
        case .flowStep:
            count()
            if after.flowGesture == nil, before.flowGesture != nil { end("coast") }
        case .flowTap:
            if case .coast? = before.flowGesture { count(); end("caught"); break }
            if open == nil { open = Gesture(started: now) }
            count()
            end("tap")
        default:
            count()
            if after.flowGesture == nil { end("stopped") }
        }
        return out
    }

    private static func line(_ g: Gesture, end: String, at now: Double) -> String {
        line(travel: g.travel, end: end, steps: g.steps, ticks: g.ticks, taps: g.taps, cut: g.cut, seconds: now - g.started)
    }

    static func line(travel: Double, end: String, steps: Int, ticks: Int, taps: Int, cut: Int, seconds: Double) -> String {
        "flow gesture: travel \(String(format: "%.2f", travel)), end \(end), steps \(steps), ticks \(ticks), taps \(taps), "
            + "cut by 25 ms \(cut), \(String(format: "%.2f", max(seconds, 0))) s"
    }
}
