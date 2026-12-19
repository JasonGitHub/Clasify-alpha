import ClasifyCore
import QuartzCore
import SwiftUI

/// Flow glide 120 (CTO-approved plan 19-12, /mnt/project-files/builder1/flow-glide-120/plan.md):
/// on the iPhone, SwiftUI draws its animations and an `.animation` TimelineView at 60 Hz, but a
/// view the app changes on each display link tick at 120 (move-120, build 135/138). So the Cover
/// Flow strip takes its place from the app's move clock (`MoveDriver`), with the curves it has
/// today: the thumb follow (`wheelShownPos`, CLA-370), the finger's drag and coast
/// (`flowShownPos`, CLA-306), and the glide to a new middle cover, `CoverFlowStrip.glide`, as its
/// closed form `CoverFlowSpring` (the same curve, `FlowGlideSpringTests`).
///
/// This holds the glide: it starts where the strip drew last and keeps its speed when a new
/// middle cover retargets it, as SwiftUI's spring does. Times are `CACurrentMediaTime` seconds.
@MainActor @Observable final class FlowGlideClock {
    /// The glide running now; nil when the strip rests (the clock is not read then).
    var spring: CoverFlowSpring?
    /// The place the strip drew last: a glide starts there. Not observed: it draws nothing.
    @ObservationIgnored private(set) var lastDrawn: Double?

    /// The motion `change` saw last. Until `change` sees a new one, the strip stays where it
    /// was (`heldPlace`): SwiftUI runs the body for a new state before its `onChange`. Observed,
    /// so the body draws again once `change` has run, also when the change starts no glide.
    private(set) var seen: Key?

    /// The clock ticks for at least this long after a change of the strip's motion. Then the
    /// glide probe keeps the link on while the strip draws frames (`PhoneFrameRate`).
    static let kick = 0.15

    /// What changes the strip's motion. A change starts or retargets the glide and kicks the clock.
    struct Key: Equatable {
        var sel: Int
        var middle: String?
        var resting: Bool
        /// CLA-343: the strip is built new when the albums' load ends (`PocketCoverFlow.stripKey`).
        var strip: Bool
        /// The thumb follow's spring and the finger's gesture: each step of them kicks the clock.
        var follow: CoverFlowSpring?
        var coasting: Bool

        init(_ state: AppState, sel: Int, middle: String?, resting: Bool, strip: Bool) {
            self.sel = sel
            self.middle = middle
            self.resting = resting
            self.strip = strip
            follow = state.wheelFollow?.spring
            coasting = state.flowCoasting
        }
    }

    /// 60 Hz fault (build 140): the strip changes between the clock and the 139 way only after it
    /// has rested this long: SwiftUI's glide (0.3 s response, no bounce) has ended by then.
    static let settle = 1.0

    /// 60 Hz fault: what restarts the wait before the strip changes its way.
    struct WayKey: Equatable {
        var wants: Bool
        var motion: Key
        var gliding: Bool
    }

    /// 60 Hz fault: the strip moves off the clock (the 139 way): no glide here, but the motion is
    /// noted, so `heldPlace` holds nothing once the strip is back on the clock.
    func reset(to key: Key) {
        spring = nil
        seen = key
    }

    /// A finger, the thumb follow or the glide drew the strip at `pos` (a strip at rest is not
    /// recorded: the body draws the new state before `change` runs).
    func drew(_ pos: Double) {
        lastDrawn = pos
    }

    /// The strip's motion changed from `old` to `new` at `now`. As SwiftUI's `.animation(glide)`
    /// on the middle cover and on `resting` did:
    /// - a new strip (CLA-343), or a new place of the same middle cover (CLA-247): no glide;
    /// - the finger or thumb lets go (`resting` turns true): a glide from the place drawn last, at
    ///   speed 0 (the place before was not animated, so SwiftUI's spring had no speed);
    /// - a new middle cover at rest: the glide retargets from its place and speed now.
    func change(from old: Key, to new: Key, now: Double) {
        defer { seen = new }
        guard new.resting else {
            spring = nil  // the follow or the finger draws the strip
            return
        }
        let target = Double(new.sel)
        if old.strip != new.strip || (old.middle == new.middle && old.resting) {
            if old.sel != new.sel || old.strip != new.strip { spring = nil }
            return
        }
        if var running = spring {
            running.retarget(target, now: now)
            spring = running
        } else {
            // At rest the strip stood on the old middle cover; after a finger or thumb it stands
            // where they drew it last (Codex on #1060: not the place drawn for the new state, which
            // the body draws before this change runs).
            let from = old.resting ? Double(old.sel) : lastDrawn ?? Double(old.sel)
            spring = from == target ? nil : CoverFlowSpring(at: from, target: target, now: now)
        }
    }

    /// Where the strip stays at `now` while the body draws a state whose change has not run yet
    /// (one frame): on the running glide (Codex on #1060: a fast step retargets it from there),
    /// on the old middle cover, or where the finger or thumb left it. Nil when the change has run,
    /// for a new strip (CLA-343), and while a finger or the thumb moves the strip.
    func heldPlace(for key: Key, now: Double) -> Double? {
        guard let seen, seen != key, seen.strip == key.strip, key.resting else { return nil }
        guard seen.resting else { return lastDrawn ?? Double(seen.sel) }
        return spring?.pos(at: now) ?? Double(seen.sel)
    }

    /// The time at which `spring` rests (`CoverFlowSpring.rests`), found in steps of 1/240 s,
    /// at most 3 s after it starts.
    static func restTime(_ spring: CoverFlowSpring) -> Double {
        var t = spring.start
        while t < spring.start + 3, !spring.rests(at: t) { t += 1.0 / 240 }
        return t
    }
}

extension PocketCoverFlow {
    /// Flow glide 120: where the strip is at the clock's time `now`, and what moves it there:
    /// the finger (drag or coast), the thumb follow, the glide, or nothing (the middle cover:
    /// `moving` false).
    /// `dateOffset` turns the clock's time into the reducer's (`Date` seconds).
    static func clockedPlace(_ state: AppState, sel: Int, glide: CoverFlowSpring?, now: Double, dateOffset: Double,
                             flowClock: (@MainActor @Sendable () -> Double)?)
        -> (pos: Double, source: CoverFlowGlide.Source, moving: Bool) {
        let date = now + dateOffset
        if let pos = state.flowShownPos(at: date) { return (pos, .finger, true) }
        if let pos = state.wheelShownPos(at: flowClock?() ?? date) { return (pos, .follow, true) }
        if let glide, !glide.rests(at: now) { return (glide.pos(at: now), .glide, true) }
        return (Double(sel), .glide, false)
    }
}

/// Flow glide 120: reads the move clock's time only while `reads`, so a strip at rest (or held
/// still by a thumb or finger) is not drawn again on each tick of a screen move.
struct FlowClockReader<Content: View>: View {
    let reads: Bool
    @ViewBuilder let content: (Double?) -> Content

    var body: some View {
        if reads {
            Reader(content: content)
        } else {
            content(nil)
        }
    }

    /// Root fix of the 60 Hz fault: the clock's time for a strip body run at `now`.
    /// A tick's body run gets the tick's frame time (as before); a run that no tick caused (a thumb
    /// touch) gets the next frame's time (`FrameTime.next`), so it draws a new place.
    static func time(_ clock: MoveClock, now: Double) -> Double {
        FrameTime.next(now: now, lastTarget: clock.now > 0 ? clock.now : nil, period: clock.period)
    }

    private struct Reader: View {
        let content: (Double?) -> Content
        @Environment(\.moveClock) private var clock

        // Read only while the strip moves on the clock (`reads`): no body run at rest reads the time.
        var body: some View { content(clock.map { FlowClockReader.time($0, now: CACurrentMediaTime()) }) }
    }
}
