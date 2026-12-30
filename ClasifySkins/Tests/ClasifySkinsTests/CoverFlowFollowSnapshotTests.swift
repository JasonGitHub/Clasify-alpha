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
/// - Film 2: a full circle, the letter, its time-out, then a turn again
///   (`cla370-follow-letter-film.txt`, pictures `...-letter-film-<n>.png`). CLA-308: the strip
///   shows the real neighbours all along (no letter strip); no jump once the letter has gone.
/// - The MATCH pictures: Pro Max + SE, White + Blue, 1x + 2x
///   (`phone-<phone>-cla370-follow-<state>-<glass>.png`, `...-1x.png`).
@MainActor
@Suite struct CoverFlowFollowSnapshotTests {
    let letters = CoverFlowSpinSnapshotTests()

    // MARK: The wheel



    // MARK: Frames

    /// The letter library (60 albums, 12 letters), Cover Flow on album `sel`.
    func library(sel: Int) -> (AppState, Artwork) {
        var (s, art) = letters.letterLibrary()
        s.top.sel = sel
        return (s, art)
    }

    /// The phone screen at reducer time `t` (the follow's closed form).
    func screen(_ state: AppState, t: Double, phone: PocketSnapshotTests.Phone, art: Artwork) -> some View {
        PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, art)
            .environment(\.animationTime, 1)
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
    /// at 60 fps until `end`, with the strip's drawn place as the view draws it.
    func run(sel: Int, events: [(Double, Double?)], end: Double,
             each: (Frame) throws -> Void = { _ in }) throws -> [Frame] {
        var (s, _) = library(sel: sel)
        var left = events
        var frames: [Frame] = []
        for n in 0...Int((end * 60).rounded()) {
            let t = Double(n) / 60
            let before = s.top.sel
            while let next = left.first, next.0 <= t {
                left.removeFirst()
                letters.reduceAt(&s, next.1.map { .wheelFollow(turned: $0) } ?? .wheelFollowEnd, next.0)
            }
            letters.reduceAt(&s, .tick, t)
            let drawn = s.wheelShownPos(at: t) ?? Double(s.top.sel)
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

    // MARK: Film 1: the spec's turn

    /// The spec's film: from album 20 a slow turn to +3.4 places, a rest of 1 s, a turn to +6.4,
    /// the lift. Each frame's place moves by less than 0.2 place; at the rest the screen does not
    /// change; the lift keeps the speed; the strip stops on album 26.

    // MARK: Film 2: the full circle and the letter

    /// A full circle in 1 s from album 20 (the letter), a hold until the letter goes, then a
    /// slow turn of 2 places and the lift. The strip shows the real neighbours all along; once
    /// the letter has gone it moves with no jump and rests on the store's album.

    // MARK: The MATCH pictures

    /// The spec's states: at rest; +0.4; near +0.5; after the lift; the last album with an outward
    /// turn; the letter coming after a full circle.
}
