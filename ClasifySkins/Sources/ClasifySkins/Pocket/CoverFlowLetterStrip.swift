import ClasifyCore
import QuartzCore
import SwiftUI

/// CLA-308 part 2 (plan 3, way 1; spec fast-spin part 2, mock 2 A): while the big letter shows,
/// a second strip with one cover per letter (`AppState.coverFlowLetterStrip`) lies over the real
/// strip. Both take their place from the glide's closed form (`CoverFlowSpring`) while one hands
/// over to the other, so the motion keeps its speed:
///
/// - The letter shows: the letter strip fades in over 0.15 s, starting at its place plus the real
///   strip's drawn offset from its album (at most 0.45 place), with the real strip's speed.
/// - A wheel step moves its place; the spring keeps its speed (the built glide's retarget).
/// - The letter times out: the real strip takes the letter strip's offset and speed at once, and
///   the letter strip fades out over it in 0.3 s.
/// - A finger drag: the letter strip fades out over the real strip, which follows the finger.
/// - Select, Play, MENU, leaving Cover Flow, Reduce Motion: the letter strip goes at once.
///
/// One object per Cover Flow, not observed: the view's timeline reads it each frame.
@MainActor final class LetterGlide {
    /// The letter strip's fades (the mock's).
    static let fadeIn = 0.15, fadeOut = 0.3
    /// The most the letter strip starts away from its place (mock 2 A).
    static let startGap = 0.45
    /// CLA-370 (CTO Q6): under the thumb's follow the real strip lags its album by up to ~1.4
    /// place on a fast circle (spring 0.15 s); the letter strip starts where it is drawn, so the
    /// 0.45 cap would make a jump (film: 0.29 place at 0.74). Steps keep the mock's 0.45.
    static let followStartGap = 1.5

    /// The letter strip's albums, by index in the Cover Flow list.
    private(set) var slots: [Int] = []
    /// The letter strip's place (in `slots`) and when it came. Nil: no letter strip.
    private(set) var letter: CoverFlowSpring?
    private(set) var cameAt = 0.0
    /// When the letter strip began to fade out. Nil while it shows.
    private(set) var leftAt: Double?
    /// The letter strip's strength when it began to fade out (Codex on #986: a finger during
    /// the fade-in fades it from there, not from full).
    private(set) var leftFrom = 1.0
    /// The real strip's place during a hand-over from the letter strip. Nil: the built glide.
    private(set) var real: CoverFlowSpring?
    /// The real strip's drawn place, so the letter strip starts where the real one is.
    let drawn = DrawnPlace()

    /// The store's letter strip changed to `strip` (`PocketCoverFlow` on each change). Select,
    /// Play, MENU and leaving cut it; a finger drag fades it over the real strip; a time-out hands
    /// its place and speed to the real strip and fades it. Reduce Motion: cuts.
    func changed(to strip: CoverFlowLetters.Strip?, in state: AppState, now: Double, reduceMotion: Bool) {
        let sel = (state.stack.last { $0.screen == .coverFlow } ?? state.top).sel
        if let strip {
            show(strip, sel: sel, now: now, reduceMotion: reduceMotion, following: state.wheelFollow != nil)
        } else {
            let cut = reduceMotion || state.top.screen != .coverFlow || state.nowOverCovers
            end(cut ? .cut : state.flowGesture != nil ? .fade : .handOver, sel: sel, now: now)
        }
    }

    /// The letter strip came, or moved to another place.
    func show(_ strip: CoverFlowLetters.Strip, sel: Int, now: Double, reduceMotion: Bool, following: Bool = false) {
        slots = strip.slots
        if reduceMotion {
            // The built glide is off: the letter strip jumps to its place, as the real one does.
            letter = CoverFlowSpring(at: Double(strip.place), now: now)
            cameAt = now - Self.fadeIn
            leftAt = nil
            real = nil
            return
        }
        if var letter, leftAt == nil {
            letter.retarget(Double(strip.place), now: now)
            self.letter = letter
            return
        }
        let seen = drawn.place(now: now)
        let gap = following ? Self.followStartGap : Self.startGap
        let off = min(max((seen?.pos ?? Double(sel)) - Double(sel), -gap), gap)
        letter = CoverFlowSpring(at: Double(strip.place) + off, speed: seen?.speed ?? 0, target: Double(strip.place), now: now)
        cameAt = now
        leftAt = nil
        real = nil
    }

    /// How the letter strip ends.
    enum End {
        /// The letter timed out: the real strip takes its place and speed, the letter strip fades out.
        case handOver
        /// A finger drag: the letter strip fades out over the real strip, which follows the finger.
        case fade
        /// Select, Play, MENU, leaving: gone at once.
        case cut
    }

    func end(_ how: End, sel: Int, now: Double) {
        // Codex on #986: a cut also ends a letter strip that is fading out already (Select or
        // Play during the fade after a finger drag) and a hand-over.
        if how == .cut {
            letter = nil
            real = nil
            offset = nil  // CLA-370
            return
        }
        guard let letter, leftAt == nil else { return }
        leftFrom = min(max((now - cameAt) / Self.fadeIn, 0), 1)
        switch how {
        case .cut:
            break
        case .fade:
            leftAt = now
        case .handOver:
            var real = letter
            real.shift(by: Double(sel) - letter.target, now: now)
            self.real = real
            leftAt = now
        }
    }

    /// Codex on #986: a finger came down during a hand-over: the real strip follows the finger
    /// at once, not the hand-over's spring (the letter strip goes on fading out).
    func fingerDown() {
        real = nil
    }

    /// Codex on #986: the selected album changed during a hand-over (a wheel step, Next or
    /// Previous): the real strip glides on to it from its place, with its speed.
    func moved(to sel: Int, now: Double) {
        guard var real else { return }
        real.retarget(Double(sel), now: now)
        self.real = real
    }

    /// Designer 2 on #986: the letter strip draws the name lines while it comes and shows (no
    /// cross-fade with the real strip's); the real strip draws them again as it fades out.
    var namesFromLetters: Bool {
        letter != nil && leftAt == nil
    }

    /// The letter strip's place and strength at `now`; nil when it does not show.
    func letterStrip(now: Double) -> (pos: Double, opacity: Double)? {
        guard let letter else { return nil }
        if let leftAt {
            let gone = (now - leftAt) / Self.fadeOut
            guard gone < 1 else {
                self.letter = nil
                return nil
            }
            return (place(letter, now), leftFrom * (1 - max(gone, 0)))
        }
        return (place(letter, now), min(max((now - cameAt) / Self.fadeIn, 0), 1))
    }

    /// The letter strip's drawn place: exactly its place once the spring rests, as the real strip
    /// at rest. The closed form only comes near it (1e-6 place 0.85 s after a fast spin), and a
    /// middle cover that far off is turned by a tiny `TurnY` angle, so its edges and reflection
    /// drew a few levels apart from the real strip's (the cut test's middle pixels).
    private func place(_ letter: CoverFlowSpring, _ now: Double) -> Double {
        letter.rests(at: now) ? letter.target : letter.pos(at: now)
    }

    /// The real strip's place during a hand-over; nil when the built glide places it.
    func realPos(now: Double) -> Double? {
        guard let real else { return nil }
        if real.rests(at: now) {
            self.real = nil
            return nil
        }
        return real.pos(at: now)
    }

    /// CLA-370: the thumb's follow took over a hand-over: the hand-over's place and speed less the
    /// follow's, gliding to 0, added to the follow's place. Nil: none.
    private(set) var offset: CoverFlowSpring?

    /// CLA-370: the thumb turns during a hand-over: the strip follows the thumb from the place
    /// and speed it has, so it does not jump. `pos` and `speed`: the follow's at this moment.
    func follow(from pos: Double, speed: Double, now: Double) {
        guard let real else { return }
        offset = CoverFlowSpring(at: real.pos(at: now) - pos, speed: real.speed(at: now) - speed, target: 0, now: now)
        self.real = nil
    }

    /// CLA-370: the offset to add to the follow's place at `now` (0 once it has faded out).
    func followOffset(now: Double) -> Double {
        guard let offset, !offset.rests(at: now) else { return 0 }
        return offset.pos(at: now)
    }

    /// The real strip hides while the letter strip shows in full (it would show through between
    /// the letter strip's covers), and shows at once when the letter strip begins to go.
    func realHidden(now: Double) -> Bool {
        letter != nil && leftAt == nil && now - cameAt >= Self.fadeIn
    }

    /// True while a frame must be drawn for the letter strip or a hand-over.
    func running(now: Double) -> Bool {
        if let offset, !offset.rests(at: now) { return true }  // CLA-370
        return letter != nil || real != nil
    }

    /// The album in the letter strip's drawn middle (the big letter's text, spec), if it shows.
    func middle(now: Double, in albums: [Album]) -> Album? {
        guard leftAt == nil, let letter, !slots.isEmpty else { return nil }
        let k = slots[max(0, min(slots.count - 1, Int(letter.pos(at: now).rounded())))]
        return albums.indices.contains(k) ? albums[k] : nil
    }

    /// The letter strip's albums, skipping any the list no longer has.
    func albums(in list: [Album]) -> [Album] {
        slots.compactMap { list.indices.contains($0) ? list[$0] : nil }
    }
}

extension EnvironmentValues {
    /// CLA-308 part 2, tests only: a `LetterGlide` that the test drives, for the film.
    @Entry var letterGlide: LetterGlide? = nil
    /// CLA-308 part 2, tests only: the clock Cover Flow's letter strip reads (the film's frames).
    @Entry var flowNow: (@MainActor @Sendable () -> Double)? = nil
    /// CLA-370, tests only: the reducer's clock that the thumb's follow is drawn at (the film).
    @Entry var flowClock: (@MainActor @Sendable () -> Double)? = nil
}

/// The real strip's drawn place and speed, from its last two frames (`CoverFlowStrip.drawn`).
@MainActor final class DrawnPlace {
    private var last: (pos: Double, at: Double)?
    private var before: (pos: Double, at: Double)?

    func note(_ pos: Double, at time: Double = CACurrentMediaTime()) {
        if let last, time - last.at < 0.0005 {
            self.last = (pos, last.at)  // the same frame drawn twice (covers and names)
            return
        }
        before = last
        last = (pos, time)
    }

    /// The place and the speed (places a second) at `now`; the speed is 0 when the strip drew no
    /// frame for 0.1 s (at rest).
    func place(now: Double) -> (pos: Double, speed: Double)? {
        guard let last else { return nil }
        guard now - last.at < 0.1, let before, last.at - before.at > 0.0005, last.at - before.at < 0.1 else { return (last.pos, 0) }
        let speed = (last.pos - before.pos) / (last.at - before.at)
        return (last.pos + speed * (now - last.at), speed)
    }
}
