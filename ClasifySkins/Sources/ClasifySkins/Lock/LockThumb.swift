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

    /// CLA-359: the HEIC encoder failed in this run, so no more are asked for (JPEG only).
    private var heicFailed = false
    /// CLA-359: the song (cover ID) whose HEIC was asked for, and whether its encode may still
    /// land. Nil once the song changes, so an earlier song's HEIC never lands, and a song is asked
    /// only once (also after "did not fit").
    private var asked: (id: String, waiting: Bool)?

    /// The second line comes this long after the first miss.
    public static let lateAfter: Double = 10

    /// The JPEG maker; tests give one that never fits (CLA-359).
    let jpegMaker: @Sendable (CGImage) -> LockThumbnail?

    /// HEIC failed on the watch twice; JPEG only, as in build 119. CLA-362 (build 117): the watch
    /// card showed the whole-card system placeholder. CLA-368 (build 121, way B with the
    /// `plainCoverImage` redraw): the card's text showed, the cover was all black; watch only.
    /// Do not turn this on without a proof on a real watch. The HEIC code and its tests stay.
    public static let heicOn = false

    /// Whether this thumb asks for HEIC; `heicOn` in the app, tests set it.
    let heic: Bool

    public init() { self.init(heic: Self.heicOn) }

    init(jpeg: @escaping @Sendable (CGImage) -> LockThumbnail? = { LockCardContent.jpegThumbnail(of: $0) }, heic: Bool) {
        jpegMaker = jpeg
        self.heic = heic
    }

    /// The thumbnail for the cover `id` (the song's small cover ID; nil: the song has none),
    /// with the small and large images if they are in memory. `smallLoading`: the small cover's
    /// load runs. `at`: seconds on any steady clock. `line`: a play log line, or nil.
    public mutating func take(id: String?, small: CGImage?, large: CGImage?, smallLoading: Bool,
                              at now: Double) -> (data: Data?, line: String?, encode: CGImage?) {
        if id != asked?.id { asked = nil }
        if let id, let kept, kept.id == id { return (kept.data, nil, nil) }
        let start = Date()
        if let id, let source = small ?? large, let jpeg = jpegMaker(source) {
            kept = (id, jpeg.data)
            missed = nil
            // CLA-359: the JPEG goes out now, as before; the HEIC is made off the main actor and
            // replaces it only for this song (`landed`).
            let ms = Int((Date().timeIntervalSince(start) * 1000).rounded())
            return (jpeg.data, jpeg.line(ms: ms), ask(id, source))
        }
        // CTO on #966 (the CLA-354 case): no JPEG fits, but HEIC is smaller and may. Asked once per
        // song; the card has no cover until it lands, as before.
        let encode = id.flatMap { id in asked?.id == id ? nil : (small ?? large).flatMap { ask(id, $0) } }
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
            return (nil, "lock card thumbnail: none, " + reason(), encode)
        }
        guard !missed.late, id != nil, now - missed.at >= Self.lateAfter else { return (nil, nil, encode) }
        self.missed?.late = true
        return (nil, "lock card thumbnail: still none after \(Int(Self.lateAfter)) s, " + reason(), encode)
    }

    /// CLA-359: the HEIC encode for `id` ended (made, encoder failed, or nothing fit). `changed`: the
    /// kept thumbnail is now the HEIC one, so the card must be sent again.
    public mutating func landed(id: String, _ result: LockHEICResult, ms: Int) -> (changed: Bool, line: String) {
        guard let asked, asked.id == id, asked.waiting else {
            return (false, "lock card thumbnail: heic for an earlier song dropped, \(ms) ms")
        }
        self.asked = (id, false)
        // No JPEG fit for this song (the CLA-354 case): nothing is kept, so the card has no cover.
        let fallback = kept?.id == id ? "jpeg kept" : "no cover"
        switch result {
        case .made(let heic):
            kept = (id, heic.data)
            missed = nil
            return (true, heic.line(ms: ms))
        case .encoderFailed:
            heicFailed = true
            return (false, "lock card thumbnail: heic failed, \(fallback), \(ms) ms")
        case .noFit:
            return (false, "lock card thumbnail: heic did not fit, \(fallback), \(ms) ms")
        }
    }

    /// The source to encode as HEIC for `id`, once per song, unless the encoder failed this run.
    private mutating func ask(_ id: String, _ source: CGImage) -> CGImage? {
        guard heic, !heicFailed else { return nil }
        asked = (id, true)
        return source
    }
}
