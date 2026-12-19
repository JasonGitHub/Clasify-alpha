import Foundation

/// CLA-308, CLA-364 (log only, CTO 12-17): how evenly the iPhone draws Cover Flow's glide.
/// Jason's screen recording of build 117 shows a new picture on only ~76 % of the screen's
/// frames while the strip moves. The screen move line (`MoveFrames`) does not cover the glide.
///
/// One line per Cover Flow visit, with the other Cover Flow lines at close. Counts and times
/// only: no album, song or artist names. Times are seconds on one clock, oldest first.
/// - frames: the times at which SwiftUI made a glide frame (`CoverFlowStrip`'s body while the
///   strip is between two places). LIMIT: frames SwiftUI made, not frames the screen showed.
/// - display ticks: a display link that runs only while the strip moves. A tick with no frame
///   made since the tick before is a screen frame with no new picture. A tick that comes more
///   than 1.5 periods after the one before is late: the main thread was busy at that frame.
///   The ticks after a glide's last frame (the strip has stopped) are not counted.
/// - covers drawn per frame, the time the cover loader's lookups took between two frames, and the
///   cover loads that ended on the main actor between two frames.
public struct CoverFlowGlide: Sendable, Equatable {
    /// A glide ends when the strip comes to rest (`rest()`). As a safety net, a glide with no
    /// frame for this long has ended too (a rest the skin did not see): the next frame starts a
    /// new one. LIMIT: a main-thread hang longer than this inside a glide splits it in two.
    public static let idle = 1.0

    private var frames: [Double] = []
    /// Seconds from the first to the last frame of each glide, added up.
    private var moving = 0.0
    private var gaps: [Double] = []
    private var coversMax = 0
    private var ticks = 0, noNewFrame = 0, late = 0
    private var period = 0.0
    private var lastTick: Double?
    private var longestTickGap = 0.0
    private var framesSinceTick = 0
    /// Ticks since the last tick that saw a new frame. They count only once a later tick sees a
    /// frame: the ticks after a glide's last frame (the strip has stopped) are not counted.
    private var heldTicks = 0, heldNoNewFrame = 0, heldLate = 0, heldLongest = 0.0
    /// The strip is at rest: the next frame starts a glide.
    private var resting = true
    /// Cover lookup time per frame (the lookups after a frame count for it), in seconds.
    private var lookups: [Double] = []
    private var lookupNow = 0.0
    private var landed = 0, landedMax = 0, framesWithLanding = 0, landedNow = 0
    /// CTO 12-18 (build 122 log): the gaps over 25 ms with a cover load landed in them, and without.
    private var slowWithLanding = 0, slowWithout = 0
    /// Build 139 log (429 ms gap with display ticks never later than 179 ms): each gap over 25 ms
    /// (from, to), and each display tick with its period, so `gapsLine` can tell a busy main
    /// thread from a strip that did not move.
    private var slowGaps: [Span] = []
    private var tickTimes: [TickTime] = []
    /// Codex on #1066: each gap and tick knows its glide, so a gap is judged by its own glide's
    /// ticks only (not by the pause between two glides).
    /// Smooth moves PR 1: `note` is the work in the gap (`MainWork.note`), set when it ends.
    struct Span: Equatable, Sendable { let from, to: Double; let glide: Int; var note: String? = nil }
    struct TickTime: Equatable, Sendable { let time, period: Double; let glide: Int }
    /// Gap fields (CTO 12-20, log only): each cover load that landed while the strip moved, with
    /// its decoded bytes (a new texture to draw), so a late gap says what landed in it.
    struct Landing: Equatable, Sendable { let time: Double; let bytes: Int }
    private var landings: [Landing] = []
    private var glideCount = 0

    /// CLA-364: what the glide asked for (the display link's range); nil before CLA-364 ran.
    public var asked: FrameRateRequest.Asked?
    /// Root fix proof: the hidden switch `flowclock60.on` kept the strip on the clock at 60 Hz.
    public var clock60 = false

    /// Flow glide 120 (log only): what moved the strip in a frame. `follow`: the thumb on the
    /// wheel and its lift glide (CLA-370); `finger`: a drag or a flick's coast (CLA-306); `glide`:
    /// the glide to a new middle cover.
    public enum Source: Sendable, Equatable { case follow, finger, glide }
    private var follow = 0, finger = 0, glided = 0
    /// Frames placed by the app's own clock (`Features.clockStrip`), not by SwiftUI's schedule.
    private var clocked = 0
    /// 60 Hz fault (build 140, log only): frames that drew the strip at a new place, of the frames
    /// that gave their place. A frame at the same place as the frame before moved nothing.
    private var places = 0, placed = 0
    private var lastPos: Double?

    public init() {}

    /// Nothing measured yet.
    public var isEmpty: Bool { frames.isEmpty }

    /// SwiftUI made a glide frame at `time`, with `covers` covers drawn; `source` moved the strip,
    /// and `clocked` says the app's clock placed it (flow glide 120).
    public mutating func frame(at time: Double, covers: Int, source: Source = .glide, clocked: Bool = false,
                               pos: Double? = nil) {
        if let pos {
            placed += 1
            if lastPos.map({ abs($0 - pos) > 0.000_001 }) ?? true { places += 1 }
        }
        lastPos = pos
        switch source {
        case .follow: follow += 1
        case .finger: finger += 1
        case .glide: glided += 1
        }
        if clocked { self.clocked += 1 }
        endLookups()
        if !resting, let last = frames.last, time - last <= Self.idle {
            gaps.append(time - last)
            moving += time - last
            if time - last > 0.025 {
                if landedNow > 0 { slowWithLanding += 1 } else { slowWithout += 1 }
                slowGaps.append(Span(from: last, to: time, glide: glideCount))
            }
        } else {
            glideCount += 1
            lastTick = nil  // the display link starts again with the glide
            dropHeldTicks()  // the last glide's ticks after its last frame
        }
        resting = false
        frames.append(time)
        coversMax = max(coversMax, covers)
        framesSinceTick += 1
        if landedNow > 0 {
            framesWithLanding += 1
            landedMax = max(landedMax, landedNow)
        }
        landedNow = 0
    }

    /// The strip came to rest: the glide ended. A stall inside a glide (no frame for a while, but
    /// no rest) stays in it as a long gap. The ticks since the last frame do not count.
    public mutating func rest() {
        resting = true
        dropHeldTicks()
    }

    /// The lookups since the last frame belong to it.
    private mutating func endLookups() {
        guard !frames.isEmpty else { return }
        lookups.append(lookupNow)
        lookupNow = 0
    }

    /// A display tick at `time`; `period` is the screen's frame time then.
    public mutating func tick(at time: Double, period: Double) {
        self.period = period
        tickTimes.append(TickTime(time: time, period: period, glide: glideCount))
        defer { lastTick = time }
        guard let last = lastTick else {
            framesSinceTick = 0
            return
        }
        let gap = time - last
        heldTicks += 1
        if framesSinceTick == 0 { heldNoNewFrame += 1 }
        if gap > 1.5 * period { heldLate += 1 }
        heldLongest = max(heldLongest, gap)
        if framesSinceTick > 0 {
            ticks += heldTicks
            noNewFrame += heldNoNewFrame
            late += heldLate
            longestTickGap = max(longestTickGap, heldLongest)
            dropHeldTicks()
        }
        framesSinceTick = 0
    }

    private mutating func dropHeldTicks() {
        heldTicks = 0
        heldNoNewFrame = 0
        heldLate = 0
        heldLongest = 0
    }

    /// The cover loader looked up covers for `seconds` (while the strip moves).
    public mutating func lookedUp(_ seconds: Double) { lookupNow += seconds }

    /// A cover load ended on the main actor while the strip moves, at `time` with `bytes`
    /// decoded (gap fields: kept only with a time).
    public mutating func loadLanded(at time: Double? = nil, bytes: Int = 0) {
        landed += 1
        landedNow += 1
        if let time { landings.append(Landing(time: time, bytes: bytes)) }
    }

    /// "cover flow glide: 4310 ms moving, 255 frames, 59 fps, longest gap 50 ms, gaps over
    /// 12 ms: 60, over 25 ms: 20, over 42 ms: 6; display ticks 259 every 17 ms, 60 with no new
    /// frame, 41 late, longest 48 ms; covers drawn per frame max 15; cover lookups per frame
    /// median 0.4 ms, max 3.1 ms; loads landed 30, at most 3 in one frame, in 25 frames".
    /// Then "; gaps over 25 ms with a landing 12, without 8" (a cover load landed in the gap).
    /// CLA-364: with `asked`, it ends with "; asked 120 yes" (or "no (switch off)").
    /// The gap limits are 1.5 frames at 120 Hz, 1.5 and 2.5 frames at 60 Hz. Nil with no frame.
    public func line() -> String? {
        guard !frames.isEmpty else { return nil }
        var all = lookups
        all.append(lookupNow)
        let glides = frames.count - gaps.count
        let fps = moving > 0 ? "\(Int((Double(frames.count - glides) / moving).rounded()))" : "-"
        func over(_ limit: Double) -> Int { gaps.filter { $0 > limit }.count }
        let ticksPart = ticks == 0 ? "display ticks 0"
            : "display ticks \(ticks) every \(ms(period)) ms, \(noNewFrame) with no new frame, \(late) late, longest \(ms(longestTickGap)) ms"
        return "cover flow glide: \(ms(moving)) ms moving, \(frames.count) frames, \(fps) fps, longest gap \(ms(gaps.max() ?? 0)) ms, "
            + "gaps over 12 ms: \(over(0.0125)), over 25 ms: \(over(0.025)), over 42 ms: \(over(0.0417)); "
            + "\(ticksPart); covers drawn per frame max \(coversMax); "
            + "cover lookups per frame median \(tenths(CoverFlowVisitLog.median(all))) ms, max \(tenths(all.max() ?? 0)) ms; "
            + "loads landed \(landed), at most \(max(landedMax, landedNow)) in one frame, in \(framesWithLanding + (landedNow > 0 ? 1 : 0)) frames"
            + "; gaps over 25 ms with a landing \(slowWithLanding), without \(slowWithout)"
            + (asked.map { "; \($0.text)" } ?? "")  // CLA-364
            + clockPart + placesPart
    }

    /// 60 Hz fault (build 140): "; places 350 of frames 709, moves per s 20, ticks per s 19":
    /// frames that drew a new place, new places and display ticks per second moving. On and off
    /// the clock, so two builds compare. Nothing when no frame gave its place.
    private var placesPart: String {
        guard placed > 0 else { return "" }
        func perSecond(_ n: Int) -> String { moving > 0 ? "\(Int((Double(n) / moving).rounded()))" : "-" }
        let way = clocked == frames.count ? "clock" : clocked == 0 ? "timeline" : "mixed"
        return "; places \(places) of frames \(placed), moves per s \(perSecond(places)), ticks per s \(perSecond(ticks))"
            + "; way \(way), clock at 60 Hz switch \(clock60 ? "on" : "off")"
    }

    /// Flow glide 120: with frames placed by the app's clock, "; clock on: drawn steps 70 of
    /// ticks 72; source follow 50, finger 0, glide 20" ("clock 30 of 40 frames" when only some
    /// were). Without such frames nothing: the line is as before.
    private var clockPart: String {
        guard clocked > 0 else { return "" }
        let clock = clocked == frames.count ? "clock on" : "clock \(clocked) of \(frames.count) frames"
        return "; \(clock): drawn steps \(ticks - noNewFrame) of ticks \(ticks); source follow \(follow), finger \(finger), glide \(glided)"
    }

    /// Build 139 log (CTO yes 15:34 JST 12-19, log only): the gaps over 25 ms, split by what the
    /// display link saw in them. "main thread late": a tick in the gap came more than 1.5 periods
    /// after the one before (the main thread was busy). "strip still": the ticks came on time, so
    /// the strip did not move (a thumb pause, a hold on a cover). "no ticks": the link did not run.
    /// "cover flow gaps: over 25 ms 70; main thread late 12, longest 179 ms; strip still 57,
    /// longest 429 ms; no ticks 1". Nil with no frame.
    public func gapsLine() -> String? {
        guard !frames.isEmpty else { return nil }
        var late: [Double] = [], still: [Double] = [], none = 0, lateNotes: [(Double, String)] = []
        for gap in slowGaps {
            // The gap's own glide's ticks that overlap it: from the last at or before it to the first after.
            let ticks = tickTimes.filter { $0.glide == gap.glide }
            let start = ticks.lastIndex { $0.time <= gap.from } ?? 0
            let end = ticks.firstIndex { $0.time >= gap.to } ?? ticks.count - 1
            guard start < end else { none += 1; continue }
            let busy = (start + 1...end).contains { ticks[$0].time - ticks[$0 - 1].time > 1.5 * ticks[$0].period }
            if busy {
                late.append(gap.to - gap.from)
                if let note = gap.note { lateNotes.append((gap.to - gap.from, note + " " + fields(gap, ticks: ticks, from: start, to: end))) }
            } else {
                still.append(gap.to - gap.from)
            }
        }
        // Smooth moves PR 1: the two longest late gaps with the work in them, when noted.
        let worst = lateNotes.enumerated().sorted { $0.element.0 != $1.element.0 ? $0.element.0 > $1.element.0 : $0.offset < $1.offset }
            .prefix(2).map { "\(ms($0.element.0)) ms \($0.element.1)" }
        let named = worst.isEmpty ? "" : "; late gaps " + worst.joined(separator: ", ")
        return "cover flow gaps: over 25 ms \(slowGaps.count); main thread late \(late.count), longest \(ms(late.max() ?? 0)) ms; "
            + "strip still \(still.count), longest \(ms(still.max() ?? 0)) ms; no ticks \(none)" + named
    }

    /// Gap fields (CTO 12-20, log only; build 150: "late gaps 367 ms (... other 179.3 ms)"): what
    /// the display link and the cover loads did in a late gap. "[link ticks 3 of 23, largest step
    /// 100 ms, covers landed 2 (3.5 MB)]": the ticks that came in the gap of those its length holds
    /// at the screen's rate, the largest step between two ticks (the link itself stopped), and the
    /// cover loads that landed in it with their decoded MB (new textures for the GPU).
    private func fields(_ gap: Span, ticks: [TickTime], from start: Int, to end: Int) -> String {
        let came = ticks[start...end].filter { $0.time > gap.from && $0.time <= gap.to }.count
        let should = Int(((gap.to - gap.from) / ticks[end].period).rounded())
        let step = (start + 1...end).map { ticks[$0].time - ticks[$0 - 1].time }.max() ?? 0
        let landed = landings.filter { $0.time > gap.from && $0.time <= gap.to }
        let mb = String(format: "%.1f", Double(landed.reduce(0) { $0 + $1.bytes }) / 1_000_000)
        return "[link ticks \(came) of \(should), largest step \(ms(step)) ms, covers landed \(landed.count) (\(mb) MB)]"
    }

    /// Smooth moves PR 1: the number of gaps over 25 ms so far, and the note of the last one.
    var slowGapCount: Int { slowGaps.count }
    mutating func noteLastSlowGap(_ note: (Double, Double) -> String) {
        guard let last = slowGaps.indices.last else { return }
        slowGaps[last].note = note(slowGaps[last].from, slowGaps[last].to)
    }

    private func ms(_ seconds: Double) -> Int { Int((seconds * 1000).rounded()) }
    private func tenths(_ seconds: Double) -> String { String(format: "%.1f", seconds * 1000) }
}

/// CLA-308 (log only, CTO 12-17): the glide measure that the skin, the display link and the
/// cover loader share on the iPhone (`CoverFlowGlide`). The app makes one; the Mac has none.
@MainActor
public final class CoverFlowGlideProbe {
    public private(set) var glide = CoverFlowGlide()
    /// The time of the last glide frame, so the display link knows when the glide ended.
    public private(set) var lastFrame: Double?
    /// Called at the first frame of a glide, to start the display link.
    public var onGlideStart: (() -> Void)?
    /// A glide runs: from its first frame until the strip rests.
    public private(set) var gliding = false
    /// Smooth moves PR 1 (log only): the work in a gap over 25 ms, asked when the gap ends
    /// (the phone: `MainWork.note`). Nil: the gaps line names no work.
    public var note: ((Double, Double) -> String)?

    public init() {}

    /// The strip is between two places: SwiftUI made a frame.
    public func frame(at time: Double, covers: Int, source: CoverFlowGlide.Source = .glide, clocked: Bool = false,
                      pos: Double? = nil) {
        let starts = !moving(at: time)
        let slow = glide.slowGapCount
        glide.frame(at: time, covers: covers, source: source, clocked: clocked, pos: pos)
        if let note, glide.slowGapCount > slow { glide.noteLastSlowGap(note) }  // smooth moves PR 1
        lastFrame = time
        gliding = true
        if starts { onGlideStart?() }
    }

    /// The strip came to rest at its place: the glide ended.
    public func rest() {
        guard gliding else { return }
        gliding = false
        glide.rest()
    }

    /// True while the strip glides: from a glide's first frame until it rests, at most
    /// `CoverFlowGlide.idle` after its last frame.
    public func moving(at time: Double) -> Bool {
        gliding && lastFrame.map { time - $0 <= CoverFlowGlide.idle } ?? false
    }

    /// A display tick. False when the glide has ended: the link stops.
    public func tick(at time: Double, period: Double) -> Bool {
        guard moving(at: time) else { return false }
        glide.tick(at: time, period: period)
        return true
    }

    public func lookedUp(_ seconds: Double, at time: Double) {
        if moving(at: time) { glide.lookedUp(seconds) }
    }

    /// `bytes`: the cover's decoded size (gap fields, log only).
    public func loadLanded(at time: Double, bytes: Int = 0) {
        if moving(at: time) { glide.loadLanded(at: time, bytes: bytes) }
    }

    /// Cover Flow closed: the visit's line, and a new measure for the next visit.
    public func close() -> String? {
        defer {
            glide = CoverFlowGlide()
            lastFrame = nil
            gliding = false
        }
        glide.asked = asked
        glide.clock60 = clock60
        return glide.line()
    }

    /// CLA-364: what the app's display link asks for while the strip glides, for the line.
    public var asked: FrameRateRequest.Asked?
    /// Root fix proof: the hidden switch `flowclock60.on` is on (`PhoneFrameRate.stripWay`).
    public var clock60 = false
}
