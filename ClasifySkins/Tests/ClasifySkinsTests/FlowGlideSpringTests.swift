import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Flow glide 120 (CTO-approved plan 19-12, gate P1): on the iPhone the Cover Flow glide takes its
/// place from the app's own 120 Hz clock with the closed form `CoverFlowSpring`, not SwiftUI's
/// `CoverFlowStrip.glide` animation. It must draw the same curve: SwiftUI's own spring, sampled,
/// within 0.25 pt on the Pro Max (one cover = 28.6 units x 1.304 = 37.3 pt).
@Suite struct FlowGlideSpringTests {
    /// 0.25 pt on the Pro Max, in covers.
    static let tolerance = 0.25 / (28.6 * 1.304)
    /// SwiftUI's spring of the built glide (`spring(response: 0.3, dampingFraction: 1)`).
    static let swiftUI = Spring(response: CoverFlowSpring.response, dampingRatio: 1)

    /// SwiftUI's place at `t` seconds after a start at `from` with `speed` (covers a second) to `to`.
    static func swiftUIPos(from: Double, speed: Double, to: Double, t: Double) -> Double {
        from + swiftUI.value(target: to - from, initialVelocity: speed, time: t)
    }

    static func swiftUISpeed(from: Double, speed: Double, to: Double, t: Double) -> Double {
        swiftUI.velocity(target: to - from, initialVelocity: speed, time: t)
    }

    static let times = stride(from: 0.0, through: 1.2, by: 1.0 / 240).map { $0 }

    @Test(arguments: [1.0, 5.0, 40.0])
    func aGlideFromRestIsSwiftUIsSpring(covers: Double) {
        let spring = CoverFlowSpring(at: 0, target: covers, now: 0)
        for t in Self.times {
            let gap = abs(spring.pos(at: t) - Self.swiftUIPos(from: 0, speed: 0, to: covers, t: t))
            #expect(gap <= Self.tolerance, "\(covers) covers at \(t) s: off by \(gap) covers")
        }
    }

    /// Fast steps: each new middle cover retargets the glide from its place and speed then.
    @Test(arguments: [[0.08], [0.15], [0.05, 0.1, 0.15]])
    func aRetargetKeepsPlaceAndSpeedAsSwiftUIs(stepsAt: [Double]) {
        var spring = CoverFlowSpring(at: 0, target: 1, now: 0)
        // SwiftUI's side, piece by piece: each piece starts where the last one is at the step.
        var from = 0.0, speed = 0.0, to = 1.0, start = 0.0
        var steps = stepsAt
        for t in Self.times {
            if let next = steps.first, t >= next {
                steps.removeFirst()
                let place = Self.swiftUIPos(from: from, speed: speed, to: to, t: next - start)
                speed = Self.swiftUISpeed(from: from, speed: speed, to: to, t: next - start)
                from = place
                to += 1
                start = next
                spring.retarget(to, now: next)
            }
            let gap = abs(spring.pos(at: t) - Self.swiftUIPos(from: from, speed: speed, to: to, t: t - start))
            #expect(gap <= Self.tolerance, "steps \(stepsAt) at \(t) s: off by \(gap) covers")
        }
    }
}

/// Flow glide 120: the glide on the clock starts, retargets and stops as SwiftUI's
/// `.animation(glide)` on the middle cover and on `resting` did; the strip's place at the clock's
/// time; the move clock's hold.
@MainActor @Suite struct FlowGlideClockTests {
    let letters = CoverFlowSpinSnapshotTests()

    func key(sel: Int, resting: Bool = true, strip: Bool = false) -> FlowGlideClock.Key {
        var s = AppState()
        s.top.sel = sel
        return FlowGlideClock.Key(s, sel: sel, middle: "album \(sel)", resting: resting, strip: strip)
    }

    @Test func aNewMiddleCoverGlidesFromTheDrawnPlaceAndARetargetKeepsTheSpeed() throws {
        let g = FlowGlideClock()
        g.drew(3)
        g.change(from: key(sel: 3), to: key(sel: 4), now: 10)
        let first = try #require(g.spring)
        #expect(first.pos(at: 10) == 3 && first.target == 4)
        // A fast second step 50 ms later: from the place and the speed then, as SwiftUI's spring.
        let place = first.pos(at: 10.05), speed = first.speed(at: 10.05)
        g.change(from: key(sel: 4), to: key(sel: 5), now: 10.05)
        let second = try #require(g.spring)
        #expect(abs(second.pos(at: 10.05) - place) < 1e-9 && abs(second.speed(at: 10.05) - speed) < 1e-9 && second.target == 5)
    }

    @Test func theLiftGlidesFromTheDrawnPlaceWithNoSpeed() throws {
        let g = FlowGlideClock()
        g.drew(6.4)
        g.change(from: key(sel: 6, resting: false), to: key(sel: 6), now: 2)
        let spring = try #require(g.spring)
        #expect(spring.pos(at: 2) == 6.4 && spring.speed(at: 2) == 0 && spring.target == 6)
    }

    /// Codex on #1060: the body draws the new middle cover before the change runs, so a glide
    /// at rest starts on the old middle cover, not on a place drawn later or long ago.
    @Test func aGlideAtRestStartsOnTheOldMiddleCover() throws {
        let g = FlowGlideClock()
        g.drew(9.7)  // an old finger place
        g.change(from: key(sel: 3), to: key(sel: 4), now: 5)
        let spring = try #require(g.spring)
        #expect(spring.pos(at: 5) == 3 && spring.target == 4)
    }

    @Test func aFollowOrAFingerHasNoGlide() {
        let g = FlowGlideClock()
        g.drew(3)
        g.change(from: key(sel: 3), to: key(sel: 4), now: 0)
        g.change(from: key(sel: 4), to: key(sel: 4, resting: false), now: 0.1)
        #expect(g.spring == nil)
    }

    /// CLA-247: the same middle cover at a new place moves there at once; CLA-343: a new strip too.
    @Test func aNewPlaceOfTheSameCoverOrANewStripHasNoGlide() {
        let g = FlowGlideClock()
        g.drew(3)
        g.change(from: key(sel: 3), to: key(sel: 4), now: 0)
        var moved = key(sel: 9)
        moved.middle = "album 4"
        g.change(from: key(sel: 4), to: moved, now: 0.1)
        #expect(g.spring == nil)
        g.drew(9)
        g.change(from: key(sel: 9), to: key(sel: 10), now: 1)
        g.change(from: key(sel: 10), to: key(sel: 10, strip: true), now: 1.1)
        #expect(g.spring == nil)
    }

    @Test func theGlideRestsAtItsRestTime() {
        let spring = CoverFlowSpring(at: 0, target: 5, now: 100)
        let end = FlowGlideClock.restTime(spring)
        #expect(spring.rests(at: end) && !spring.rests(at: end - 1.0 / 240) && end < 101.5)
    }

    @Test func theStripsPlaceAtTheClocksTime() {
        let (s, _) = letters.letterLibrary()
        var state = s
        state.top.sel = 7
        let glide = CoverFlowSpring(at: 6, target: 7, now: 50)
        let mid = PocketCoverFlow.clockedPlace(state, sel: 7, glide: glide, now: 50.1, dateOffset: 0, flowClock: nil)
        #expect(mid.source == .glide && abs(mid.pos - glide.pos(at: 50.1)) < 1e-12 && mid.pos > 6 && mid.pos < 7)
        let end = PocketCoverFlow.clockedPlace(state, sel: 7, glide: glide, now: 52, dateOffset: 0, flowClock: nil)
        #expect(end.pos == 7 && !end.moving && mid.moving)
        let none = PocketCoverFlow.clockedPlace(state, sel: 7, glide: nil, now: 50.1, dateOffset: 0, flowClock: nil)
        #expect(none.pos == 7 && !none.moving)
    }

    /// Root fix of the 60 Hz fault (build 140): a thumb touch between two ticks retargets the
    /// strip; its body run must draw the next frame's place, not the last tick's (the same place).
    @Test func aTouchBetweenTwoTicksMovesTheStrip() {
        let (s, _) = letters.letterLibrary()
        var state = s
        state.top.sel = 4
        let d = MoveDriver()
        d.tick(at: 1.0, period: 1.0 / 60)
        let touch = CoverFlowSpring(at: 3, target: 4, now: 1.005)  // starts at the touch's time
        let t = FlowClockReader<EmptyView>.time(d.clock, now: 1.005)
        let place = PocketCoverFlow.clockedPlace(state, sel: 4, glide: touch, now: t, dateOffset: 0, flowClock: nil)
        #expect(place.pos > 3)  // on main: 3, the same place as at the last tick
        // The tick's own body run, and a touch run for the same frame, give the same place.
        let tick = FlowClockReader<EmptyView>.time(d.clock, now: 0.99)
        #expect(tick == 1.0)
        d.tick(at: 1.0 + 1.0 / 60, period: 1.0 / 60)
        #expect(FlowClockReader<EmptyView>.time(d.clock, now: 1.01) == d.clock.now)
    }

    /// The strip's hold keeps the clock ticking apart from the moves: `finish` ends moves only, and
    /// a hold never moves the time.
    @Test func aHoldKeepsTheClockRunningApartFromTheMoves() {
        let d = MoveDriver()
        let begun = Count()
        d.onBegin = { begun.n += 1 }
        d.tick(at: 10)
        d.hold(until: 10.15)
        #expect(d.running && begun.n == 1 && d.now == 10)
        d.hold(until: 10.1)  // an earlier end changes nothing
        #expect(begun.n == 1)
        d.finish()
        #expect(d.running)
        d.tick(at: 10.2)
        #expect(!d.running)
    }
}

/// Flow glide 120: pictures for the design check. Each frame of a glide is drawn twice on the
/// Pro Max: where SwiftUI's spring puts the strip today (`CoverFlowStrip.glide`) and where the
/// clocked strip puts it (`PocketCoverFlow.clockedPlace` with `FlowGlideClock`), side by side with
/// their difference x8 (`phone-pro-max-flow120-<glide>-<frame>.png`, every 4th frame of 120 a
/// second, 1x), and `flow120-<glide>.txt`: frame, time, the two places in covers, the gap in
/// points, and the pixels that differ.
@MainActor @Suite struct FlowGlidePictureTests {
    let letters = CoverFlowSpinSnapshotTests()

    /// A 1-cover glide, and 3 fast steps 60 ms apart, from album 20.
    @Test(arguments: [("one", [0.0]), ("three", [0.0, 0.06, 0.12])])
    func aGlideDrawsAsTodayOnTheClock(name: String, steps: [Double]) throws {
        let (library, art) = letters.letterLibrary()
        var state = library
        state.top.sel = 20
        let phone = try #require(PocketSnapshotTests.phones.first { $0.name == "pro-max" })
        let clock = FlowGlideClock()
        clock.drew(20)
        // SwiftUI's side, piece by piece, as `FlowGlideSpringTests` does.
        var from = 20.0, speed = 0.0, to = 20.0, start = 0.0
        var left = steps
        var lines = ["frame t(s) today clocked gap(pt) pixels-differing"]
        let ptPerCover = 28.6 * 1.304
        for n in 0...60 {
            let t = Double(n) / 120
            while let next = left.first, t >= next {
                left.removeFirst()
                let place = from + FlowGlideSpringTests.swiftUI.value(target: to - from, initialVelocity: speed, time: next - start)
                speed = FlowGlideSpringTests.swiftUI.velocity(target: to - from, initialVelocity: speed, time: next - start)
                from = place
                to += 1
                start = next
                let old = FlowGlideClock.Key(state, sel: Int(to) - 1, middle: "m\(Int(to) - 1)", resting: true, strip: false)
                let new = FlowGlideClock.Key(state, sel: Int(to), middle: "m\(Int(to))", resting: true, strip: false)
                clock.change(from: old, to: new, now: next)
            }
            let today = from + FlowGlideSpringTests.swiftUI.value(target: to - from, initialVelocity: speed, time: t - start)
            var s = state
            s.top.sel = Int(to)
            let clocked = PocketCoverFlow.clockedPlace(s, sel: Int(to), glide: clock.spring, now: t, dateOffset: 0, flowClock: nil).pos
            let gap = abs(today - clocked) * ptPerCover
            #expect(gap <= 0.25, "\(name) at \(t) s: \(gap) pt apart")
            var differing = 0
            if n % 4 == 0 {
                let a = try letters.picture(letters.screen(s, realPos: today, phone: phone, art: art), scale: 1)
                let b = try letters.picture(letters.screen(s, realPos: clocked, phone: phone, art: art), scale: 1)
                let (sheet, count) = try Self.sideBySide(a, b)
                differing = count
                try letters.save(sheet, "phone-pro-max-flow120-\(name)-\(String(format: "%02d", n))")
            }
            lines.append(String(format: "%d %.4f %.4f %.4f %.3f %d", n, t, today, clocked, gap, differing))
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try lines.joined(separator: "\n").write(toFile: dir + "/flow120-\(name).txt", atomically: true, encoding: .utf8)
        }
    }

    /// Today | clocked | their difference x8, and the count of pixels that differ by more than 8.
    static func sideBySide(_ a: CGImage, _ b: CGImage) throws -> (CGImage, Int) {
        let w = a.width, h = a.height
        let ra = NSBitmapImageRep(cgImage: a), rb = NSBitmapImageRep(cgImage: b)
        let out = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w * 3, pixelsHigh: h, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                bytesPerRow: 0, bitsPerPixel: 0))
        let ctx = try #require(NSGraphicsContext(bitmapImageRep: out))
        ctx.cgContext.draw(a, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.cgContext.draw(b, in: CGRect(x: w, y: 0, width: w, height: h))
        var count = 0
        var pa = [Int](repeating: 0, count: 4), pb = [Int](repeating: 0, count: 4), px = [0, 0, 0, 255]
        for y in 0..<h {
            for x in 0..<w {
                ra.getPixel(&pa, atX: x, y: y)
                rb.getPixel(&pb, atX: x, y: y)
                let d = (0..<3).map { abs(pa[$0] - pb[$0]) }.max() ?? 0
                if d > 8 { count += 1 }
                px[0] = min(255, d * 8)
                px[1] = px[0]
                px[2] = px[0]
                out.setPixel(&px, atX: 2 * w + x, y: y)
            }
        }
        return (try #require(out.cgImage), count)
    }
}

/// Flow glide 120: SwiftUI runs the body for a new state before its `onChange`: until the change
/// has run, the strip stays where it was, so no frame shows the new middle cover before the glide.
@MainActor @Suite struct FlowGlideHoldTests {
    func key(sel: Int, resting: Bool = true, strip: Bool = false) -> FlowGlideClock.Key {
        var s = AppState()
        s.top.sel = sel
        return FlowGlideClock.Key(s, sel: sel, middle: "album \(sel)", resting: resting, strip: strip)
    }

    @Test func theStripStaysUntilTheChangeHasRun() throws {
        let g = FlowGlideClock()
        #expect(g.heldPlace(for: key(sel: 3), now: 0) == nil)  // nothing seen yet
        g.change(from: key(sel: 3), to: key(sel: 3), now: 0)
        #expect(g.heldPlace(for: key(sel: 3), now: 0) == nil)
        #expect(g.heldPlace(for: key(sel: 4), now: 0) == 3)  // the body's frame before the change
        g.change(from: key(sel: 3), to: key(sel: 4), now: 1)
        #expect(g.heldPlace(for: key(sel: 4), now: 1) == nil)
        // A fast step (Codex on #1060): on the running glide, not on its target 4.
        let glide = try #require(g.spring)
        let mid = glide.pos(at: 1.05)
        #expect(mid > 3.1 && mid < 3.9)
        #expect(g.heldPlace(for: key(sel: 5), now: 1.05) == mid)
        g.change(from: key(sel: 4), to: key(sel: 5), now: 1.05)
        #expect(abs((g.spring?.pos(at: 1.05) ?? 0) - mid) < 1e-9)  // the retarget goes on from the same place
        // A lift: where the finger left it.
        g.change(from: key(sel: 5), to: key(sel: 5, resting: false), now: 2)
        g.drew(5.6)
        #expect(g.heldPlace(for: key(sel: 6), now: 2) == 5.6)
        // A new strip (CLA-343) and a moving finger are not held.
        #expect(g.heldPlace(for: key(sel: 5, resting: false), now: 2) == nil)
        g.change(from: key(sel: 5, resting: false), to: key(sel: 6), now: 3)
        #expect(g.heldPlace(for: key(sel: 6, strip: true), now: 3) == nil)
    }
}
