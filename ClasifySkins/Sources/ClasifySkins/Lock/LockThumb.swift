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

    /// CLA-359: a HEIC encode failed in this run, so no more are asked for (JPEG only).
    private var heicFailed = false

    /// The second line comes this long after the first miss.
    public static let lateAfter: Double = 10

    /// The JPEG maker; tests give one that never fits (CLA-359).
    let jpegMaker: @Sendable (CGImage) -> LockThumbnail?

    public init() { jpegMaker = { LockCardContent.jpegThumbnail(of: $0) } }

    init(jpeg: @escaping @Sendable (CGImage) -> LockThumbnail?) { jpegMaker = jpeg }

    /// The thumbnail for the cover `id` (the song's small cover ID; nil: the song has none),
    /// with the small and large images if they are in memory. `smallLoading`: the small cover's
    /// load runs. `at`: seconds on any steady clock. `line`: a play log line, or nil.
    public mutating func take(id: String?, small: CGImage?, large: CGImage?, smallLoading: Bool,
                              at now: Double) -> (data: Data?, line: String?, encode: CGImage?) {
        if let id, let kept, kept.id == id { return (kept.data, nil, nil) }
        let start = Date()
        if let id, let source = small ?? large, let jpeg = jpegMaker(source) {
            kept = (id, jpeg.data)
            missed = nil
            // CLA-359: the JPEG goes out now, as before; the HEIC is made off the main actor and
            // replaces it only for this song (`landed`).
            let ms = Int((Date().timeIntervalSince(start) * 1000).rounded())
            return (jpeg.data, jpeg.line(ms: ms), heicFailed ? nil : source)
        }
        // Made only for a line: "did not fit" encodes the picture again for its numbers.
        func reason() -> String {
            if id == nil { return "no cover" }
            guard let image = small ?? large else {
                return (smallLoading ? "small cover loading" : "small cover not loading (refused or failed)") + ", large not in memory"
            }
            return "did not fit (" + LockCardContent.thumbnailMiss(of: image) + ")"
        }
        let key = id ?? ""
        guard let missed, missed.id == key else {
            self.missed = (key, now, false)
            return (nil, "lock card thumbnail: none, " + reason(), nil)
        }
        guard !missed.late, id != nil, now - missed.at >= Self.lateAfter else { return (nil, nil, nil) }
        self.missed?.late = true
        return (nil, "lock card thumbnail: still none after \(Int(Self.lateAfter)) s, " + reason(), nil)
    }

    /// CLA-359: the HEIC encode for `id` ended (nil: it failed or nothing fit). `changed`: the
    /// kept thumbnail is now the HEIC one, so the card must be sent again.
    public mutating func landed(id: String, _ result: LockHEICResult, ms: Int) -> (changed: Bool, line: String) {
        landed(id: id, result.thumbnail, ms: ms)  // CLA-359: test first
    }

    mutating func landed(id: String, _ heic: LockThumbnail?, ms: Int) -> (changed: Bool, line: String) {
        guard let kept, kept.id == id else { return (false, "lock card thumbnail: heic for an earlier song dropped, \(ms) ms") }
        guard let heic else {
            heicFailed = true
            return (false, "lock card thumbnail: heic failed, jpeg kept, \(ms) ms")
        }
        self.kept = (id, heic.data)
        return (true, heic.line(ms: ms))
    }
}
