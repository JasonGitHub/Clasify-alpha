import Foundation

/// Flow glide 120, root fix of the 60 Hz fault (build 140, CTO-approved plan 12-19): the time of
/// the screen frame that a body run draws into. The display link's tick gives the time its frame
/// shows (`targetTimestamp`); a body run that no tick caused (a thumb touch) shows in the next
/// frame after `now`, so it takes that frame's time, not the last tick's.
public enum FrameTime {
    /// A last tick older than this is stale (the link stopped): no frame grid then.
    public static let stale = 0.1

    /// The time of the frame that a body run at `now` shows in, on the grid of the last tick's
    /// target `lastTarget` and the frame time `period`.
    public static func next(now: Double, lastTarget: Double?, period: Double?) -> Double {
        guard let lastTarget, lastTarget.isFinite else { return now }
        if now <= lastTarget { return lastTarget }  // the tick's own frame
        // No frame time, or a stale tick (the link stopped): no frame grid, the time now.
        guard let period, period.isFinite, period > 0, now - lastTarget <= stale else { return now }
        return lastTarget + ((now - lastTarget) / period).rounded(.up) * period
    }
}
