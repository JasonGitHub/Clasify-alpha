import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Move-120 plan 3 (CTO-approved 12-19): screen moves can take their place from the phone's own
/// 120 Hz clock (`MoveDriver`) instead of a SwiftUI animation, which the phone draws at 60 Hz.
@MainActor @Suite struct MoveDriverTests {
    @Test func aComingScreenWaitsForItsMoveAndEndsAtItsEnd() {
        let d = MoveDriver()
        #expect(d.progress(entering: 5) == 0)  // its move has not begun yet: still at the start
        d.begin(seq: 5, length: 0.4, curve: nil, at: 10)
        #expect(d.progress(entering: 5) == 0)
        d.tick(at: 10.1)
        #expect(abs(d.progress(entering: 5) - 0.25) < 1e-9)
        d.tick(at: 10.05)  // a late, older time never moves it back
        #expect(abs(d.progress(entering: 5) - 0.25) < 1e-9)
        d.tick(at: 11)
        #expect(d.progress(entering: 5) == 1)
    }

    @Test func aLeavingScreenFollowsTheFirstMoveAfterIt() {
        let d = MoveDriver()
        #expect(d.progress(leaving: 4) == 0)  // the move that takes it away has not begun
        d.begin(seq: 5, length: 0.4, curve: nil, at: 10)
        d.tick(at: 10.2)
        #expect(abs(d.progress(leaving: 4) - 0.5) < 1e-9)
        // A newer move begins before the old one ends: the screen that left with move 5 keeps
        // move 5's time; the screen of move 5 now leaves with move 6, from its start.
        d.begin(seq: 6, length: 0.4, curve: nil, at: 10.2)
        d.tick(at: 10.3)
        #expect(abs(d.progress(leaving: 4) - 0.75) < 1e-9)
        #expect(abs(d.progress(leaving: 5) - 0.25) < 1e-9)
        #expect(abs(d.progress(entering: 6) - 0.25) < 1e-9)
    }

    // MARK: - CLA-375: the move starts at SwiftUI's first animated frame

    /// Build 145, pop seq 8: SwiftUI drew its first frame about 40 ms after the state change. A
    /// pending move keeps both sides at their start places until then, and the clock keeps ticking.
    @Test func aPendingMoveKeepsBothSidesAtTheirStart() {
        let d = MoveDriver()
        d.begin(seq: 5, length: 0.4, curve: nil, at: 10, pending: true)
        d.tick(at: 10.01)
        d.tick(at: 10.024)
        #expect(d.progress(entering: 5) == 0)
        #expect(d.progress(leaving: 4) == 0)
        #expect(d.running)
    }

    @Test func aStartedMoveFollowsItsTimeFromTheFirstFrame() {
        let d = MoveDriver()
        d.begin(seq: 5, length: 0.4, curve: nil, at: 10, pending: true)
        d.tick(at: 10.03)
        d.started(seq: 5, at: 10.04)
        #expect(d.progress(entering: 5) == 0)  // the last tick is before its start
        d.tick(at: 10.14)
        #expect(abs(d.progress(entering: 5) - 0.25) < 1e-9)
        #expect(abs(d.progress(leaving: 4) - 0.25) < 1e-9)
        d.tick(at: 10.5)
        #expect(d.progress(entering: 5) == 1)
        #expect(!d.running)
    }

    /// The first frame already shows part of the animation: the clock starts that much earlier,
    /// so the slide and SwiftUI's parts are at the same place.
    @Test func aFirstFrameAlreadyPartWayStartsTheClockEarlier() {
        let d = MoveDriver()
        d.begin(seq: 5, length: 0.4, curve: nil, at: 10, pending: true)
        d.started(seq: 5, at: 10.04, part: 0.1)  // started at 10.0
        d.tick(at: 10.14)
        #expect(abs(d.progress(entering: 5) - 0.35) < 1e-9)
        d.started(seq: 5, at: 11, part: 0)  // once only: a started move keeps its start
        #expect(abs(d.progress(entering: 5) - 0.35) < 1e-9)
    }

    /// No first frame (no probe, or SwiftUI drew none): the move starts at the first tick
    /// `stall` seconds after its begin, so no screen waits for ever.
    @Test func aPendingMoveWithNoFirstFrameStartsAtTheStall() {
        let d = MoveDriver()
        d.begin(seq: 5, length: 0.4, curve: nil, at: 10, pending: true)
        d.tick(at: 10.05)
        #expect(d.progress(entering: 5) == 0)
        d.tick(at: 10.11)  // `stall` (0.1 s) after its begin: starts here
        #expect(d.progress(entering: 5) == 0)
        d.tick(at: 10.21)
        #expect(abs(d.progress(entering: 5) - 0.25) < 1e-9)
    }

    @Test func aMoveWithNoWaitStartsAtItsBeginAsBefore() {
        let d = MoveDriver()
        d.begin(seq: 5, length: 0.4, curve: nil, at: 10)
        d.tick(at: 10.1)
        #expect(abs(d.progress(entering: 5) - 0.25) < 1e-9)
    }

    /// Build 151, three fast Backs: pop seq 7's first frame came 18 ms after its begin while
    /// cut pop seq 6's probe animation still ran, and the probe's value said 0.45 of the way.
    /// The clock starts from the time since the begin through the curve (about 0.12), not ahead.
    @Test func aMoveBegunWhileACutMovesProbeRunsStartsAtItsOwnTime() {
        let curve = PocketScreen.curve(.phone)
        let d = MoveDriver()
        d.begin(seq: 7, length: 0.28, curve: curve, at: 10, pending: true)
        d.tick(at: 10.018)
        d.started(seq: 7, at: 10.018, part: curve.inverse.value(at: 0.45))
        let own = curve.value(at: 0.018 / 0.28)
        #expect(abs(d.progress(entering: 7) - own) < 1e-9, "\(d.progress(entering: 7)), own time \(own)")
        #expect(own < 0.2)
    }

    /// Build 152, a single push: "waited 45 ms, part from value 0.12, from time 0.35". SwiftUI's
    /// animation starts at its first frame, so it draws 0.12 there: the move starts at 0.12, and
    /// every place after it follows from that start, at each 1/240 s (as before build 152).
    @Test func aSingleMoveStartsAtTheProbesPlace() {
        let curve = PocketScreen.curve(.phone)
        let d = MoveDriver()
        d.begin(seq: 6, length: 0.28, curve: curve, at: 10, pending: true)
        d.tick(at: 10.045)
        let part = curve.inverse.value(at: 0.12)
        d.started(seq: 6, at: 10.045, part: part)
        #expect(abs(d.progress(entering: 6) - 0.12) < 1e-4, "\(d.progress(entering: 6)), 152 gave 0.35")
        let start = 10.045 - part * 0.28
        var t = 10.045
        while t < 10.4 {
            d.tick(at: t)
            let want = t - start >= 0.28 ? 1 : curve.value(at: (t - start) / 0.28)
            #expect(abs(d.progress(entering: 6) - want) < 1e-9, "t \(t)")
            t += 1.0 / 240
        }
    }

    /// Build 152 "move start" pairs (place from the probe's value, place from the time): the move
    /// starts at the smaller one. Single moves: the value; after a cut move: the time.
    @Test(arguments: [(0.12, 0.35), (0.12, 0.25), (0.14, 0.02), (0.56, 0.01)])
    func aMoveStartsAtTheSmallerOfValueAndTime(value: Double, time: Double) {
        let curve = PocketScreen.curve(.phone)
        let d = MoveDriver()
        d.begin(seq: 6, length: 0.28, curve: curve, at: 10, pending: true)
        let at = 10 + curve.inverse.value(at: time) * 0.28
        d.tick(at: at)
        d.started(seq: 6, at: at, part: curve.inverse.value(at: value))
        #expect(abs(d.progress(entering: 6) - min(value, time)) < 1e-4,  // the curve undone and done again
                "value \(value), time \(time): \(d.progress(entering: 6))")
    }

    /// The part stays in 0...1: a first frame after the whole length with a probe part past 1 ends
    /// the move; one before its begin (another clock's time) starts it at 0.
    @Test func thePartFromTimeIsClamped() {
        let d = MoveDriver()
        d.begin(seq: 5, length: 0.4, curve: nil, at: 10, pending: true)
        d.started(seq: 5, at: 10.6, part: 1.5)
        d.tick(at: 10.6)
        #expect(d.progress(entering: 5) == 1)
        let e = MoveDriver()
        e.begin(seq: 5, length: 0.4, curve: nil, at: 10, pending: true)
        e.started(seq: 5, at: 9.9, part: 0.3)
        e.tick(at: 10.1)
        #expect(abs(e.progress(entering: 5) - 0.5) < 1e-9)  // started at 9.9 with part 0
    }

    @Test func theProbesPartIsHowFarItsValueWent() {
        #expect(MoveProbe.Recorder.part(7.5, from: 7, to: 8) == 0.5)
        #expect(MoveProbe.Recorder.part(8.5, from: 7, to: 8) == 1)
        #expect(MoveProbe.Recorder.part(6.5, from: 7, to: 8) == 0)
        #expect(MoveProbe.Recorder.part(7, from: 7, to: 7) == nil)
        #expect(MoveProbe.Recorder.part(5.5, from: 7, to: 5) == 0.75)  // a way back from a later seq
    }

    @Test func aMoveThatCutsOffAnotherStartsFromTheValueDrawnLast() {
        let r = MoveProbe.Recorder()
        r.start("push", seq: 1, from: 0)
        r.tick(0.2)  // seq 1 is drawn at 0.2 when seq 2 begins; the model value is already 1
        let interrupted = r.finish({ _, _, _ in }, nil)
        #expect(interrupted)
        let from = r.baseline(interrupted: interrupted, model: 1)
        #expect(from == 0.2)
        #expect(MoveProbe.Recorder.part(0.4, from: from, to: 2) ?? 0 > 0)  // its first frames count
        #expect(r.baseline(interrupted: false, model: 1) == 1)  // after a move that ended: as before
    }

    @Test func finishPutsEveryMoveAtItsEnd() {
        let d = MoveDriver()
        d.begin(seq: 1, length: 0.28, curve: PocketScreen.curve(.phone), at: 3)
        d.finish()  // no tick came at all (the link stopped, the app left): never stuck part way
        #expect(d.progress(entering: 1) == 1)
        #expect(d.progress(leaving: 0) == 1)
    }

    @Test func onlyTheLastFewMovesAreKept() {
        let d = MoveDriver()
        for seq in 1...20 { d.begin(seq: seq, length: 0.28, curve: nil, at: Double(seq)) }
        #expect(d.moves.count == MoveDriver.keep)
        #expect(d.progress(entering: 2) == 1)  // long gone: home
    }

    /// P2: the clocked push uses SwiftUI's own curve type with today's numbers, and it agrees
    /// with the push's curve (`PushTiming.progress`) within 0.25 pt on a Pro Max (430 pt wide)
    /// at every 1/240 s.
    @Test func theClockedPushIsTodaysCurve() {
        let push = PushTiming.phone
        let curve = PocketScreen.curve(push)
        let d = MoveDriver()
        d.begin(seq: 1, length: push.time, curve: curve, at: 0)
        var worst = 0.0
        for i in 0...Int(push.time * 240) {
            let t = Double(i) / 240
            d.tick(at: t)
            let clocked = ClockedSide.side(progress: d.progress(entering: 1), from: 1, to: 0)
            let today = 1 - push.progress(at: t)
            worst = max(worst, abs(clocked - today) * 430)
        }
        #expect(worst < 0.25, "worst \(worst) pt")
    }

    /// CLA-393: the set 158 walk drew a clocked screen at 0.13 while its clock said 0.00 (pop seq
    /// 9): SwiftUI animated `ScreenMove.side`, as it is `Animatable`. The modifier a clocked
    /// whole-screen move draws with is not, so only the clock moves it. Today's way still animates.
    @Test func theClockedScreenMoveIsNotAnimatable() {
        #expect(!Self.animatable(ClockedSide.screenMove(side: 0)))
        #expect(Self.animatable(ScreenMove(side: 0)))
    }

    /// P2: the doors' time is linear in the clock, as their SwiftUI animation (`.linear`), and
    /// `DoorsStage` shapes it the same way at every 1/240 s.
    @Test func theClockedDoorsAreTodaysStages() {
        for forward in [true, false] {
            let length = forward ? DoorsStage.openTime : DoorsStage.closeTime
            let d = MoveDriver()
            d.begin(seq: 1, length: length, curve: nil, at: 0)
            for i in 0..<Int((length * 240).rounded()) {  // the end itself: `finish` and the tests above
                let t = Double(i) / 240
                d.tick(at: t)
                let coming = ClockedSide.side(progress: d.progress(entering: 1), from: 1, to: 0)
                let going = ClockedSide.side(progress: d.progress(leaving: 0), from: 0, to: -1)
                #expect(Self.close(DoorsStage(side: coming, forward: forward), DoorsStage(side: 1 - t / length, forward: forward)))
                #expect(Self.close(DoorsStage(side: going, forward: forward), DoorsStage(side: -t / length, forward: forward)))
            }
        }
    }
}

extension MoveDriverTests {
    static func animatable(_ modifier: Any) -> Bool { modifier is any Animatable }

    static func close(_ a: DoorsStage, _ b: DoorsStage) -> Bool {
        abs(a.open - b.open) < 1e-9 && abs(a.headerY - b.headerY) < 1e-9 && abs(a.names - b.names) < 1e-9
    }
}

@MainActor final class Count {
    var n = 0
}

/// Move-120 plan 3 (CTO 12-19): the no-tick safety, a move cut short, and the no-driver path.
@MainActor @Suite struct MoveDriverSafetyTests {
    @Test func aMoveThatHearsNoTickFor100msEndsAtItsEnd() {
        let d = MoveDriver()
        d.begin(seq: 1, length: 0.28, curve: nil, at: 10)
        #expect(d.check(at: 10.05))  // 50 ms: still running
        d.tick(at: 10.08)
        #expect(d.check(at: 10.17))  // 90 ms after the last tick: still running
        #expect(d.progress(entering: 1) < 1)
        #expect(!d.check(at: 10.19))  // 110 ms with no tick: ended
        #expect(d.progress(entering: 1) == 1)
        #expect(d.progress(leaving: 0) == 1)
        #expect(!d.running)
    }

    /// Codex on #1053: an early end does not move the time ahead, so the next move gets its
    /// whole time.
    @Test func aMoveAfterAStalledOneGetsItsWholeTime() {
        let d = MoveDriver()
        d.begin(seq: 1, length: 0.5, curve: nil, at: 10)  // doors
        #expect(!d.check(at: 10.11))  // no tick: ended
        #expect(d.progress(entering: 1) == 1)
        d.begin(seq: 2, length: 0.28, curve: nil, at: 10.2)  // a push
        #expect(d.progress(entering: 2) == 0)
        d.tick(at: 10.34)
        #expect(abs(d.progress(entering: 2) - 0.5) < 1e-9)
        #expect(d.progress(leaving: 1) < 1)
    }

    @Test func aMoveWithTicksRunsToItsEndAndStops() {
        let d = MoveDriver()
        let began = Count()
        d.onBegin = { began.n += 1 }
        d.begin(seq: 1, length: 0.28, curve: nil, at: 0)
        #expect(began.n == 1)
        var t = 0.0
        while t < 0.28 {
            t += 1.0 / 120
            d.tick(at: t)
            #expect(d.check(at: t + 0.002) == (t < 0.28))
        }
        #expect(d.progress(entering: 1) == 1)
        #expect(!d.check(at: 5))  // at rest no watch ends anything
    }

    /// Build 138 (CTO 12-19): the first pop was cut at 135 ms by a quick second press. Every
    /// screen still ends at its place: the screen that left first ends with its own move, the
    /// one the pop brought in leaves with the second move, and the newest comes home.
    @Test func aMoveCutShortBySecondPressEndsEveryScreenAtItsPlace() {
        let d = MoveDriver()
        let curve = PocketScreen.curve(.phone)
        d.begin(seq: 1, length: 0.28, curve: curve, at: 0)  // the pop: screen 0 leaves, screen 1 comes
        d.tick(at: 0.135)
        let cut = ClockedSide.side(progress: d.progress(entering: 1), from: 1, to: 0)
        #expect(cut > 0 && cut < 1)  // part way at the second press
        d.begin(seq: 2, length: 0.28, curve: curve, at: 0.135)  // screen 1 leaves, screen 2 comes
        var t = 0.135
        while t < 0.135 + 0.28 {
            t += 1.0 / 120
            d.tick(at: t)
            #expect(d.check(at: t) == (t < 0.135 + 0.28))
        }
        #expect(ClockedSide.side(progress: d.progress(leaving: 0), from: 0, to: -1) == -1)
        #expect(ClockedSide.side(progress: d.progress(leaving: 1), from: 0, to: -1) == -1)
        #expect(ClockedSide.side(progress: d.progress(entering: 2), from: 1, to: 0) == 0)
        #expect(!d.running)
    }

    /// With no driver (the Mac, previews, tests) every move uses
    /// today's transitions; Reduce Motion has none, with or without the clock.
    @Test func noDriverIsTodaysPath() {
        #expect(MoveWay.of(reduceMotion: false, driver: false) == .today)
        #expect(MoveWay.of(reduceMotion: false, driver: true) == .clocked)
        #expect(MoveWay.of(reduceMotion: true, driver: false) == .none)
        #expect(MoveWay.of(reduceMotion: true, driver: true) == .none)
    }
}

/// CLA-375 part 2 (build 150, CTO-approved plan cause-2.md): a move begun while another still
/// runs. Places are in points on a 300 pt screen; the list box's right edge on a half screen is
/// 150 pt plus the whole screen's offset.
@MainActor @Suite struct MoveOverlapTests {
    let length = 0.28
    let curve = PocketScreen.curve(.phone)
    let step = 1.0 / 120

    /// The offset in screen widths, as `Push` and `ScreenMove` draw it.
    func offset(_ p: (side: Double, forward: Bool)) -> Double { Push.offset(side: p.side, forward: p.forward) }

    /// Where a screen that came with move `screen` is drawn, in screen widths: its side that comes in
    /// and, once it leaves, its side that goes out, one inside the other.
    static func drawn(_ clock: MoveClock, screen: Int, leaves: Bool, forward: Bool, kind: ClockedKind = .push) -> Double {
        let into = ClockedSide.place(clock: clock, moving: screen > 0 ? 0.5 : 0, entering: true, seq: screen, came: screen,
                                     from: 1, to: 0, forward: forward, kind: kind)
        let out = ClockedSide.place(clock: clock, moving: 0.5, entering: false, seq: screen, came: screen,
                                    from: 0, to: -1, forward: forward, kind: kind)
        return Push.offset(side: into.side, forward: into.forward) + (leaves ? Push.offset(side: out.side, forward: out.forward) : 0)
    }

    /// SwiftUI's `moving` of a side that came in with a move begun at `start`: in motion until its end.
    func moving(_ t: Double, start: Double) -> Double { t < start + length ? 1 - (t - start) / length * 0.999 : 0 }

    /// Build 150, three fast Backs: pop seq 5 (whole, list to Playlists) begun at 0, pop seq 6
    /// (half to half) at 0.15. The whole screen that came with seq 5 stays and gets seq 6 in its
    /// transition. Its box edge must move exactly as with seq 5 alone: from its place at 0.15
    /// only toward the rest (150 pt), never past it, never back (build 150: 203 -> 382 -> 218,
    /// and a step back up at 131-148 ms).
    @Test func threeFastBacksKeepTheBoxEdgeBetweenItsPlaceAndItsRest() {
        let alone = MoveDriver(), both = MoveDriver()
        for d in [alone, both] { d.begin(seq: 5, length: length, curve: curve, at: 0, forward: false) }
        var t = 0.0, last = -Double.infinity, edges: [Double] = []
        while t < 0.6 {
            if t >= 0.15 && both.moves.count == 1 {
                both.begin(seq: 6, length: length, curve: curve, at: 0.15, pending: true, forward: false)
            }
            if t >= 0.154 { both.started(seq: 6, at: 0.154) }
            alone.tick(at: t); both.tick(at: t)
            let seq = t >= 0.15 ? 6 : 5  // the transition's seq: `navSeq` at the last update
            let m = moving(t, start: 0)
            let mine = ClockedSide.place(clock: both.clock, moving: m, entering: true, seq: seq, came: 5,
                                         from: 1, to: 0, forward: false)
            let lone = ClockedSide.place(clock: alone.clock, moving: m, entering: true, seq: 5, came: 5,
                                         from: 1, to: 0, forward: false)
            let edge = 150 + offset(mine) * 300
            #expect(abs(edge - (150 + offset(lone) * 300)) < 1e-6, "t \(t): \(edge) pt, alone \(150 + offset(lone) * 300) pt")
            #expect(edge <= 150 + 1e-9, "t \(t): \(edge) pt is past the rest")
            #expect(edge >= last - 1e-9, "t \(t): \(edge) pt went back from \(last) pt")
            last = edge
            edges.append(edge)
            t += step
        }
        #expect(edges.last == 150)
    }

    /// Two earlier moves: content that came with push seq 4 is cut at 100 ms by push seq 5 and
    /// leaves from where it is drawn, then only toward its end (-1), never past it.
    @Test func aSideCutWhileComingLeavesFromWhereItIs() {
        let d = MoveDriver()
        d.begin(seq: 4, length: length, curve: curve, at: 0)
        d.tick(at: 0.1)
        let cut = offset(ClockedSide.place(clock: d.clock, moving: 0.6, entering: true, seq: 4, came: 4,
                                           from: 1, to: 0, forward: true))
        #expect(cut > 0.1 && cut < 0.9)
        d.begin(seq: 5, length: length, curve: curve, at: 0.1, pending: true)
        var t = 0.1, last = cut, first = true
        while t < 0.6 {
            if t >= 0.104 { d.started(seq: 5, at: 0.104) }
            d.tick(at: t)
            let now = Self.drawn(d.clock, screen: 4, leaves: true, forward: true)
            if first { #expect(abs(now - cut) < 1e-9, "leaves from \(now), drawn at \(cut)"); first = false }
            #expect(now <= last + 1e-9, "t \(t): \(now) went back from \(last)")
            #expect(now >= -1 - 1e-9, "t \(t): \(now) is past the end")
            last = now
            t += step
        }
        #expect(abs(last + 1) < 1e-9)
    }

    /// A pop cut by a push: the screen still coming in keeps the pop's way; the one leaving
    /// starts where the pop had drawn it.
    @Test func aPopCutByAPushKeepsItsWay() {
        let d = MoveDriver()
        d.begin(seq: 5, length: length, curve: curve, at: 0, forward: false)
        d.tick(at: 0.1)
        let drawn = offset(ClockedSide.place(clock: d.clock, moving: 0.6, entering: true, seq: 5, came: 5,
                                             from: 1, to: 0, forward: false))
        #expect(drawn < -0.1)  // from the left
        d.begin(seq: 6, length: length, curve: curve, at: 0.1, forward: true)
        // Still coming in (a whole screen that stays): the pop's way, though the push goes the other way.
        let staying = ClockedSide.place(clock: d.clock, moving: 0.6, entering: true, seq: 6, came: 5,
                                        from: 1, to: 0, forward: true)
        #expect(!staying.forward && abs(offset(staying) - drawn) < 1e-9)
        // Leaving (list content): from where it is drawn, then to the push's end (-1).
        #expect(abs(Self.drawn(d.clock, screen: 5, leaves: true, forward: true) - drawn) < 1e-9)
        d.tick(at: 0.5)
        #expect(abs(Self.drawn(d.clock, screen: 5, leaves: true, forward: true) + 1) < 1e-9)
    }

    /// One strip: whatever the ways and the times of three presses, the screens lie side by side, a
    /// screen that a newer one has replaced is hidden from its place, none jumps at a press, and the
    /// newest ends in place.
    @Test(arguments: [0.03, 0.08, 0.15, 0.25]) func threePressesMoveOneStrip(after: Double) {
        for ways in [[true, true, true], [true, false, true], [false, true, true], [true, true, false], [false, false, true]] {
            for kind in [ClockedKind.push, .screen] {
                let d = MoveDriver()
                var was: [Double] = [], t = 0.0
                while t < 2 * after + length + 0.05 {
                    let begun = min(Int((t + 1e-9) / after) + 1, 3)
                    if d.moves.count < begun {
                        d.begin(seq: begun, length: length, curve: curve, at: t, pending: begun > 1, forward: ways[begun - 1],
                                whole: kind == .screen)
                    }
                    if d.moves.last?.pending == true, t > Double(begun - 1) * after + 0.004 { d.started(seq: begun, at: t) }
                    d.tick(at: t)
                    let places = (0...begun).map { Self.drawn(d.clock, screen: $0, leaves: $0 < begun, forward: ways[begun - 1], kind: kind) }
                    for i in 1...begun {  // each screen lies beside the one before it
                        #expect(abs(places[i] - places[i - 1] - (ways[i - 1] ? 1 : -1)) < 1e-9, "\(ways) \(kind) t \(t): \(places)")
                    }
                    for i in 0..<begun {
                        let covered = (i + 1...begun).contains { abs(places[$0] - places[i]) < 1e-9 }
                        #expect(d.clock.replaced(i, kind) == covered, "\(ways) \(kind) t \(t): screen \(i) of \(places)")
                    }
                    for (a, b) in zip(was, places) { #expect(abs(a - b) < 0.12, "\(ways) \(kind) t \(t): a jump from \(a) to \(b)") }
                    was = places
                    t += 1.0 / 240
                }
                #expect(abs(was[3]) < 1e-9)
            }
        }
    }

    /// A list slide inside a whole screen that still comes in moves only the lists, and the other way
    /// round: each layer is a strip of its own. The doors move alone.
    @Test func theTwoLayersAndTheDoorsDoNotMoveEachOther() {
        let d = MoveDriver()
        d.begin(seq: 1, length: length, curve: curve, at: 0, whole: true)
        d.begin(seq: 2, length: length, curve: curve, at: 0.05)
        d.tick(at: 0.12)
        let whole = d.progress(entering: 1), list = d.progress(entering: 2)
        #expect(whole > list && list > 0)
        #expect(abs(Self.drawn(d.clock, screen: 0, leaves: true, forward: true, kind: .screen) + whole) < 1e-9)
        #expect(abs(Self.drawn(d.clock, screen: 1, leaves: false, forward: true, kind: .screen) - (1 - whole)) < 1e-9)
        #expect(abs(Self.drawn(d.clock, screen: 2, leaves: false, forward: true) - (1 - list)) < 1e-9)
        let before = Self.drawn(d.clock, screen: 2, leaves: false, forward: true)
        d.begin(seq: 3, length: length, curve: nil, at: 0.12, doors: true, whole: true)
        #expect(abs(Self.drawn(d.clock, screen: 2, leaves: false, forward: true) - before) < 1e-9)
        #expect(!d.clock.replaced(2, .screen))
    }

    /// #1459: a side keeps the kind (doors or push) of its own move while the next move runs, for
    /// every pair of kinds: a screen that comes in has the move it came with, also when its
    /// transition is made again (`seq` 6), and one that leaves has the first move after it.
    @Test(arguments: [(true, true), (true, false), (false, true), (false, false)])
    func aSideKeepsTheKindOfItsOwnMove(first: Bool, next: Bool) {
        let d = MoveDriver()
        #expect(d.clock.doors(entering: true, seq: 5, came: 5) == nil)  // not begun yet: the state's kind
        d.begin(seq: 5, length: length, curve: curve, at: 0, doors: first)
        #expect(d.clock.doors(entering: true, seq: 5, came: 5) == first)
        #expect(d.clock.doors(entering: false, seq: 4, came: 4) == first)
        d.begin(seq: 6, length: length, curve: curve, at: 0.1, doors: next)
        #expect(d.clock.doors(entering: true, seq: 6, came: 5) == first)
        #expect(d.clock.doors(entering: false, seq: 4, came: 4) == first)
        #expect(d.clock.doors(entering: true, seq: 6, came: 6) == next)
        #expect(d.clock.doors(entering: false, seq: 5, came: 5) == next)
        // The old main menu under Cover Flow: only when it leaves with doors that open.
        #expect(d.clock.opensDoors(leaving: 4) == first)
        #expect(!d.clock.opensDoors(leaving: 6))  // on the screen now
        d.begin(seq: 7, length: length, curve: curve, at: 0.2, forward: false, doors: true)  // MENU: the doors close
        #expect(!d.clock.opensDoors(leaving: 6))
    }

    /// No change for a single move: a lone push and a lone pop give today's place at each tick
    /// (`side(progress:)` of the move, the environment's way) for the screen that comes and the
    /// one that goes.
    @Test func aSingleMoveIsPlaceByPlaceAsBefore() {
        for forward in [true, false] {
            let d = MoveDriver()
            d.begin(seq: 3, length: 0.28, curve: curve, at: 10, forward: true)  // an older move, long over
            d.tick(at: 11)
            d.begin(seq: 4, length: length, curve: curve, at: 20, forward: forward)
            var t = 20.0
            while t < 20.5 {
                d.tick(at: t)
                let m = t < 20 + length ? 0.5 : 0
                let coming = ClockedSide.place(clock: d.clock, moving: m, entering: true, seq: 4, came: 4,
                                               from: 1, to: 0, forward: forward)
                let going = ClockedSide.place(clock: d.clock, moving: m, entering: false, seq: 3, came: 3,
                                              from: 0, to: -1, forward: forward)
                let today = m <= 0 ? (0.0, -0.0) : (ClockedSide.side(progress: d.progress(entering: 4), from: 1, to: 0),
                                                    ClockedSide.side(progress: d.progress(leaving: 3), from: 0, to: -1))
                #expect(coming.side == today.0 && coming.forward == forward)
                #expect(going.side == (m <= 0 ? 0 : today.1) && going.forward == forward)
                t += 1.0 / 240
            }
        }
    }

    @Test func theListContentCameWithTheMoveOfItsIdentity() {
        var s = AppState()
        s.navSeq = 9
        #expect(PocketScreen.contentCame(7, s) == 7)
        #expect(PocketScreen.contentCame(-2, s) == 9)  // Cover Flow's content: the move now, as before
    }
}
