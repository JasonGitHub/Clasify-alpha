import CoreGraphics
import Foundation

/// CLA-354 (build 112 log, 22:27:22 JST 12-16): the lock card's thumbnail for the playing song.
/// It comes from the small cover, or else from the large one already in memory (the one the sharp
/// file is written from), so a song whose small cover is not loaded still has one. The first
/// thumbnail of a song is kept, so a small cover that comes later makes no second card with other
/// bytes. When a song has none, one play log line says why, and one more if it is still missing
/// 10 s later (a load that hangs). No IDs in the lines.
public struct LockThumb {
    private var kept: (id: String, data: Data)?
    /// The song (cover ID; "" for no cover) whose miss was logged, when, and whether the 10 s line went.
    private var missed: (id: String, at: Double, late: Bool)?

    /// The second line comes this long after the first miss.
    public static let lateAfter: Double = 10

    public init() {}

    /// The thumbnail for the cover `id` (the song's small cover ID; nil: the song has none),
    /// with the small and large images if they are in memory. `smallLoading`: the small cover's
    /// load runs. `at`: seconds on any steady clock. `line`: a play log line, or nil.
    public mutating func take(id: String?, small: CGImage?, large: CGImage?, smallLoading: Bool,
                              at now: Double) -> (data: Data?, line: String?) {
        if let id, let kept, kept.id == id { return (kept.data, nil) }
        if let id, let data = LockCardContent.thumbnail(small: small, large: large) {
            kept = (id, data)
            missed = nil
            return (data, nil)
        }
        let reason: String
        if id == nil {
            reason = "no cover"
        } else if small == nil && large == nil {
            reason = (smallLoading ? "small cover loading" : "small cover not loading (refused or failed)") + ", large not in memory"
        } else {
            reason = "did not fit"
        }
        let key = id ?? ""
        guard let missed, missed.id == key else {
            self.missed = (key, now, false)
            return (nil, "lock card thumbnail: none, " + reason)
        }
        guard !missed.late, id != nil, now - missed.at >= Self.lateAfter else { return (nil, nil) }
        self.missed?.late = true
        return (nil, "lock card thumbnail: still none after \(Int(Self.lateAfter)) s, " + reason)
    }
}
