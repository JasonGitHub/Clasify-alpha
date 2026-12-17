import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-370 (Jason "ok" 23:51 JST 12-17, mock "New"): the phone's Cover Flow strip follows the
/// thumb on the wheel.
///
/// - The wheel sends `.wheelFollow` only on a screen that follows, on the phone, once a press is
///   a turn, and not with Reduce Motion (CTO Q3, Q5); the follow makes no click in the skin.
/// - Film 1 (the spec's): a slow turn of 3.4 places, a rest of 1 s, a turn to 6.4, the lift; every
///   frame at 60 fps at 1x on the Pro Max (`phone-pro-max-cla370-follow-film-<n>.png`) with
///   `cla370-follow-film.txt` (frame, time, target, drawn place, speed, middle cover, click).
/// - Film 2: a full circle, the letter, its time-out and hand-over, then a turn again
///   (`cla370-follow-letter-film.txt`, pictures `...-letter-film-<n>.png`). It measures the
///   letter strip's start against the real strip (CTO Q6) and checks the hand-overs both ways.
/// - The MATCH pictures: Pro Max + SE, White + Blue, 1x + 2x
///   (`phone-<phone>-cla370-follow-<state>-<glass>.png`, `...-1x.png`).
@MainActor
@Suite struct CoverFlowFollowSnapshotTests {
    let letters = CoverFlowLetterSnapshotTests()

    // MARK: The wheel

    @Test func theWheelFollowsOnlyAFollowingScreensTurnOnThePhone() {
        #expect(ClickWheel.followsTurn(follows: true, phone: true, reduceMotion: false, turning: true))
        #expect(!ClickWheel.followsTurn(follows: true, phone: true, reduceMotion: false, turning: false))  // a press
        #expect(!ClickWheel.followsTurn(follows: true, phone: true, reduceMotion: true, turning: true))  // Reduce Motion: steps
        #expect(!ClickWheel.followsTurn(follows: true, phone: false, reduceMotion: false, turning: true))  // the Mac
        #expect(!ClickWheel.followsTurn(follows: false, phone: true, reduceMotion: false, turning: true))  // other screens
    }

    @Test func theFollowMakesNoClickInTheSkin() {
        #expect(!PocketSkin.clicks(.wheelFollow(turned: 30)) && !PocketSkin.clicks(.wheelFollowEnd))
    }

    // MARK: Frames

    /// The letter library (60 albums, 12 letters), Cover Flow on album `sel`.
    func library(sel: Int) -> (AppState, Artwork) {
        var (s, art) = letters.letterLibrary()
        s.top.sel = sel
        return (s, art)
    }

    /// The phone screen at reducer time `t` (the follow's closed form) and glide time `t`.
    func screen(_ state: AppState, glide: LetterGlide, t: Double, phone: PocketSnapshotTests.Phone, art: Artwork) -> some View {
        PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, art)
            .environment(\.animationTime, 1)
            .environment(\.letterGlide, glide)
            .environment(\.flowNow, { t })
            .environment(\.flowClock, { t })
            .frame(width: phone.size.width, height: phone.size.height)
    }

    /// One frame of a script: the store after the thumb's events up to `t` and a tick at `t`, and
    /// the real strip's drawn place as the view draws it.
    struct Frame {
        let t: Double
        let state: AppState
        let drawn: Double
        let clicked: Bool
    }

    /// Runs `events` (time, angle since the turn started; nil = the lift) on Cover Flow at `sel`,
    /// at 60 fps until `end`. The glide hears the store's letter strip and the follow's moves
    /// during a hand-over, as the view does, and notes the drawn place each frame.
    func run(sel: Int, events: [(Double, Double?)], end: Double, glide: LetterGlide,
             each: (Frame) throws -> Void = { _ in }) throws -> [Frame] {
        var (s, _) = library(sel: sel)
        var left = events
        var frames: [Frame] = []
        var strip = s.coverFlowLetterStrip
        for n in 0...Int((end * 60).rounded()) {
            let t = Double(n) / 60
            let before = s.top.sel
            while let next = left.first, next.0 <= t {
                left.removeFirst()
                let place = s.wheelFollow?.place
                letters.reduceAt(&s, next.1.map { .wheelFollow(turned: $0) } ?? .wheelFollowEnd, next.0)
                if s.wheelFollow?.place != place, glide.realPos(now: next.0) != nil, s.letterUntil == 0, let f = s.wheelFollow {
                    glide.follow(from: f.spring.pos(at: next.0), speed: f.spring.speed(at: next.0), now: next.0)
                }
            }
            letters.reduceAt(&s, .tick, t)
            if s.coverFlowLetterStrip != strip {
                strip = s.coverFlowLetterStrip
                glide.changed(to: strip, in: s, now: t, reduceMotion: false)
            }
            let drawn = glide.realPos(now: t) ?? s.wheelShownPos(at: t).map { $0 + glide.followOffset(now: t) } ?? Double(s.top.sel)
            glide.drawn.note(drawn, at: t)
            let frame = Frame(t: t, state: s, drawn: drawn, clicked: s.top.sel != before)
            frames.append(frame)
            try each(frame)
        }
        return frames
    }

    /// Thumb events at 120 Hz turning from `from` to `to` degrees between `start` and `end`.
    func turn(_ from: Double, _ to: Double, _ start: Double, _ end: Double) -> [(Double, Double?)] {
        let count = Int(((end - start) * 120).rounded())
        var events: [(Double, Double?)] = []
        for i in 0...count {
            let part = Double(i) / Double(count)
            let time: Double = start + Double(i) / 120
            let angle: Double = from + (to - from) * part
            events.append((time, angle))
        }
        return events
    }

    func png(_ image: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    /// CTO Q6: under the follow the letter strip starts at the real strip's drawn offset, past
    /// the steps' 0.45 cap; without a follow the cap stays.
    @Test func theLetterStripStartsWhereTheFollowDrewTheStrip() throws {
        let strip = CoverFlowLetters.Strip(slots: [0, 5, 10], place: 1)
        for following in [true, false] {
            let glide = LetterGlide()
            glide.drawn.note(4.26, at: 0.9)
            glide.drawn.note(4.26, at: 0.95)
            glide.show(strip, sel: 5, now: 1.0, reduceMotion: false, following: following)
            let pos = try #require(glide.letterStrip(now: 1.0)).pos
            #expect(abs(pos - (following ? 0.26 : 0.55)) < 1e-6, "following \(following): \(pos)")
        }
    }

    // MARK: Film 1: the spec's turn

    /// The spec's film: from album 20 a slow turn to +3.4 places, a rest of 1 s, a turn to +6.4,
    /// the lift. Each frame's place moves by less than 0.2 place; at the rest the screen does not
    /// change; the lift keeps the speed; the strip stops on album 26.
    @Test func theFollowFilm() throws {
        let (_, art) = library(sel: 20)
        let phone = try #require(PocketSnapshotTests.phones.first { $0.name == "pro-max" })
        let glide = LetterGlide()
        let events: [(Double, Double?)] = turn(0, 81.6, 0.5, 2.0) + turn(81.6, 153.6, 3.0, 4.0) + [(4.0, nil)]
        var lines = ["frame t(s) target drawn speed sel click"]
        var rest: [Data] = [], turning: Set<Data> = [], n = 0
        let frames = try run(sel: 20, events: events, end: 4.8, glide: glide) { f in
            defer { n += 1 }
            let image = try letters.picture(screen(f.state, glide: glide, t: f.t, phone: phone, art: art), scale: 1)
            try letters.save(image, "phone-pro-max-cla370-follow-film-\(String(format: "%03d", n))")
            if f.t > 2.4 && f.t < 2.95, let data = png(image) { rest.append(data) }
            if f.t > 1.0 && f.t < 1.5, let data = png(image) { turning.insert(data) }
            let speed = f.state.wheelFollow?.spring.speed(at: f.t) ?? 0
            lines.append(String(format: "%d %.3f %@ %.4f %.3f %d %@", n, f.t, f.state.wheelFollow.map { String(format: "%.4f", $0.place) } ?? "-",
                                f.drawn, speed, f.state.top.sel, f.clicked ? "click" : ""))
        }
        let steps = zip(frames, frames.dropFirst()).map { abs($1.drawn - $0.drawn) }
        #expect((steps.max() ?? 1) < 0.2, "largest step per frame \(steps.max() ?? 0)")
        #expect(Set(rest).count == 1, "the screen changes during the rest")
        #expect(turning.count > 20, "the screen moves during the turn: \(turning.count) pictures")
        #expect(frames.filter(\.clicked).count == 6, "one click per cover: \(frames.filter(\.clicked).count)")
        let last = try #require(frames.last)
        #expect(last.state.top.sel == 26 && last.state.wheelFollow == nil && last.drawn == 26)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try lines.joined(separator: "\n").write(toFile: dir + "/cla370-follow-film.txt", atomically: true, encoding: .utf8)
        }
    }

    // MARK: Film 2: the full circle and the letter

    /// A full circle in 0.86 s from album 20 (the letter), a hold until the letter goes and hands
    /// its place back, then a slow turn of 2 places and the lift. Writes the letter strip's start
    /// against the real strip (CTO Q6) and checks the hand-overs for jumps.
    @Test func theLetterFilm() throws {
        let (_, art) = library(sel: 20)
        let phone = try #require(PocketSnapshotTests.phones.first { $0.name == "pro-max" })
        let glide = LetterGlide()
        let events: [(Double, Double?)] = turn(0, 420, 0.5, 1.5) + turn(420, 468, 3.6, 4.4) + [(4.4, nil)]
        var lines = ["frame t(s) sel drawn real-hidden letter(pos opacity) hand-over offset"]
        var startNote = "", n = 0, startJump = 1.0
        var came = false
        let frames = try run(sel: 20, events: events, end: 5.2, glide: glide) { f in
            defer { n += 1 }
            let shown = glide.letterStrip(now: f.t)
            if let shown, !came, let strip = f.state.coverFlowLetterStrip {
                came = true
                // Q6: the real strip's offset from its album at the start, and the letter strip's.
                let real = f.drawn - Double(f.state.top.sel), letter = shown.pos - Double(strip.place)
                startJump = abs(real - letter)
                startNote = String(format: "letter start: real offset %.3f, letter strip offset %.3f, jump %.3f place", real, letter, startJump)
                print("CLA-370 " + startNote)
            }
            if n % 2 == 0 {
                let image = try letters.picture(screen(f.state, glide: glide, t: f.t, phone: phone, art: art), scale: 1)
                try letters.save(image, "phone-pro-max-cla370-follow-letter-film-\(String(format: "%03d", n))")
            }
            lines.append(String(format: "%d %.3f %d %.4f %@ %@ %@ %.4f", n, f.t, f.state.top.sel, f.drawn,
                                glide.realHidden(now: f.t) ? "yes" : "no",
                                shown.map { String(format: "(%.3f %.2f)", $0.pos, $0.opacity) } ?? "-",
                                glide.realPos(now: f.t) != nil ? "yes" : "no", glide.followOffset(now: f.t)))
        }
        #expect(came, "the letter showed")
        // CTO Q6: the letter strip starts where the real strip is drawn (no jump at its start).
        #expect(startJump < 0.05, "\(startNote)")
        // The real strip shows (not hidden) from the hand-over on: no jump there, nor when the
        // thumb turns again during or after it.
        let after = frames.filter { $0.t > 2.0 && !glide.realHidden(now: $0.t) }
        let steps = zip(after, after.dropFirst()).map { abs($1.drawn - $0.drawn) }
        #expect((steps.max() ?? 1) < 0.35, "largest step after the letter \(steps.max() ?? 0)")
        let last = try #require(frames.last)
        #expect(last.state.wheelFollow == nil && last.drawn == Double(last.state.top.sel))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try ([startNote] + lines).joined(separator: "\n").write(toFile: dir + "/cla370-follow-letter-film.txt", atomically: true, encoding: .utf8)
        }
    }

    // MARK: The MATCH pictures

    /// The spec's states: at rest; +0.4; near +0.5; after the lift; the last album with an outward
    /// turn; the hand-over to the letter (its fade-in).
    @Test func theFollowsStates() throws {
        let (_, art) = library(sel: 20)
        for phone in PocketSnapshotTests.phones where phone.name != "16" {
            for glass in [ScreenGlass.white, .blue] {
                func shoot(_ name: String, _ f: Frame, _ g: LetterGlide) throws {
                    var s = f.state
                    s.screenGlass = glass
                    let view = screen(s, glide: g, t: f.t, phone: phone, art: art)
                    let file = "phone-\(phone.name)-cla370-follow-\(name)-\(glass.rawValue.lowercased())"
                    try letters.save(try letters.picture(view, scale: 2), file)
                    try letters.save(try letters.picture(view, scale: 1), file + "-1x")
                }
                func at(_ name: String, sel: Int = 20, _ events: [(Double, Double?)], _ t: Double) throws {
                    let g = LetterGlide()
                    let frames = try run(sel: sel, events: events, end: t, glide: g)
                    try shoot(name, try #require(frames.last), g)
                }
                try at("rest", [], 0.5)
                try at("plus-0.4", [(0.1, 0), (0.2, 9.6)], 1.0)
                try at("near-half", [(0.1, 0), (0.2, 11.5)], 1.0)
                try at("after-lift", [(0.1, 0), (0.2, 9.6), (1.0, nil)], 1.0 + 4.0 / 60)
                try at("end-outward", sel: 57, turn(0, 96, 0.1, 1.5) + [(1.6, 120)], 2.0)
                // The hand-over to the letter: 4 frames into its fade-in.
                let g = LetterGlide()
                var fade: Frame?
                _ = try run(sel: 20, events: turn(0, 420, 0.5, 1.5), end: 1.6, glide: g) { f in
                    if fade == nil, let shown = g.letterStrip(now: f.t), shown.opacity > 0.3 { fade = f }
                }
                let frame = try #require(fade)
                // Drawn again at that moment: a new glide that hears the same script up to it.
                let g2 = LetterGlide()
                let again = try run(sel: 20, events: turn(0, 420, 0.5, 1.5).filter { $0.0 <= frame.t }, end: frame.t, glide: g2)
                try shoot("letter-fade-in", try #require(again.last), g2)
            }
        }
    }
}
