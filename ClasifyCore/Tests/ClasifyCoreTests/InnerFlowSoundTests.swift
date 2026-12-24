import Synchronization
import Testing
@testable import ClasifyCore

/// #1240 (Designer 2's call 12-23, under Jason's word for today: the album screen sounds as the
/// front's Cover Flow): the store's click and tap (`onFlowTick`) for the album screen's strip.
/// A finger's drag ticks per album that comes to the middle, a lift's glide ticks per album it
/// brings there, a tap on a side cover ticks once; nothing else that moves the strip ticks, and
/// a strip that does not move is silent (also at both ends). The flowTickGap limit holds.
@Suite @MainActor struct InnerFlowSoundTests {
    final class Clock: Sendable {
        let time = Mutex(100.0)
        var now: Double { time.withLock { $0 } }
        func wait(_ seconds: Double) { time.withLock { $0 += seconds } }
    }

    /// The album screen (ten albums) with album `middle` in the middle at rest, and its ticks.
    @MainActor final class Phone {
        let clock = Clock()
        let store: Store
        var ticks: [Double] = []

        init(middle: Int = 4) {
            var s = InnerAlbumsTests.wide()
            if s.innerIndex != middle { ClasifyCoreTests.send(&s, .flowTap(index: middle), now: 0) }
            let clock = self.clock
            var env = Dependencies(now: { clock.now }, random: { _ in 0 })
            env.sleep = { clock.wait($0) }
            let library = FakeLibrary()
            library.words = .appleMusic  // the store takes the library's words: Apple Music's albums
            store = Store(player: FakePlayer(), library: library, state: s, env: env, platform: .phone)
            store.onFlowTick = { [unowned self] in ticks.append(clock.now) }
            #expect(store.state.innerShows && store.state.innerIndex == middle)
            #expect(abs(store.state.innerPlace(at: 100) - Double(middle)) < 1e-6)  // the glide from 0 s rests
        }

        /// Sends each action, `gap` seconds apart.
        func fingers(_ actions: [Action], gap: Double = 0.03) {
            for action in actions {
                store.send(action)
                clock.wait(gap)
            }
        }

        /// The glide's ticks to their end.
        func coast() async { await store.innerTicker?.value }
    }

    @Test func aDragTicksOncePerAlbumThatComesToTheMiddle() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDragTicksOncePerAlbumThatComesToTheMiddle") }

        let p = Phone()
        p.fingers([0.0, -0.3].map { Action.flowDrag(travel: $0) })
        #expect(p.ticks.isEmpty)  // still album 4
        p.fingers([-0.6, -1.0, -1.4, -1.8, -2.2].map { Action.flowDrag(travel: $0) })
        #expect(p.ticks.count == 2 && p.store.state.innerIndex == 6)
        p.fingers([-1.8, -1.2].map { Action.flowDrag(travel: $0) })  // back by one
        #expect(p.ticks.count == 3 && p.store.state.innerIndex == 5)
    }

    @Test func aDragPastTheEndIsSilent() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDragPastTheEndIsSilent") }

        let p = Phone(middle: 0)
        p.fingers([0.0, 0.5, 1.5, 3].map { Action.flowDrag(travel: $0) })  // the give before the first album
        #expect(p.ticks.isEmpty && p.store.state.innerIndex == 0)
        p.fingers([.flowLift(velocity: 0)])
        #expect(p.store.innerTicker == nil && p.ticks.isEmpty)
    }

    @Test func aDragTicksAtMostEvery25ms() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDragTicksAtMostEvery25ms") }

        let p = Phone()
        p.fingers([0.0, -3].map { Action.flowDrag(travel: $0) }, gap: 0.005)  // three albums in one move
        p.fingers([-4.0].map { Action.flowDrag(travel: $0) }, gap: 0.005)  // one more, 5 ms later
        #expect(p.ticks.count == 1)
    }

    @Test func aLiftsGlideTicksAtEachAlbumItBringsToTheMiddle() async {
        let p = Phone(middle: 1)
        p.fingers([0.0, -0.2].map { Action.flowDrag(travel: $0) })
        p.fingers([.flowLift(velocity: 12)], gap: 0)
        let start = p.clock.now, steps = Store.innerSteps(p.store.state, now: start)
        let target = p.store.state.innerIndex
        #expect(target > 3 && !steps.isEmpty)
        await p.coast()
        // Each step at its time, at most one per flowTickGap.
        var expected: [Double] = [], last = -Double.infinity
        for step in steps where start + step.time - last >= Store.flowTickGap {
            last = start + step.time
            expected.append(last)
        }
        #expect(p.ticks.count == expected.count && p.ticks.count >= 1)
        for (tick, want) in zip(p.ticks, expected) { #expect(abs(tick - want) < 1e-9) }
    }

    @Test func aLiftWhereTheStripRestsIsSilent() async {
        let p = Phone()
        p.fingers([0.0, -1].map { Action.flowDrag(travel: $0) })
        #expect(p.ticks.count == 1)
        p.fingers([.flowLift(velocity: 0)])
        await p.coast()
        #expect(p.ticks.count == 1)
    }

    @Test func aFingerOnTheGlideStopsItsTicks() async {
        let p = Phone(middle: 0)
        p.fingers([0.0, -0.2].map { Action.flowDrag(travel: $0) })
        p.fingers([.flowLift(velocity: 12)], gap: 0)
        let ticker = p.store.innerTicker
        #expect(ticker != nil)
        p.fingers([.flowDrag(travel: 0)], gap: 0)  // the finger catches the strip at once
        await ticker?.value
        #expect(p.ticks.isEmpty)
    }

    @Test func aTapOnASideCoverTicksOnceHoweverFar() async {
        let p = Phone()
        p.fingers([.flowTap(index: 7)])
        await p.coast()
        p.clock.wait(2)
        #expect(p.ticks.count == 1 && p.store.state.innerIndex == 7 && p.store.innerTicker == nil)
        p.fingers([.flowTap(index: 6)])
        #expect(p.ticks.count == 2)
    }

    @Test func theMiddleCoverAndTheBarSongDoNotTickHere() async {
        // The middle cover opens: a press (the skin's click, the phone's press tap), no step.
        let p = Phone()
        p.fingers([.flowTap(index: 4)])
        #expect(p.store.state.inner.open && p.ticks.isEmpty)
        p.fingers([.songTap(row: 0), .albumClose], gap: 1)
        // The bar's song brings its album back from another place: one press, no steps.
        p.fingers([.flowTap(index: 8)], gap: 2)
        #expect(p.ticks.count == 1)
        p.fingers([.barSongTap], gap: 2)
        await p.coast()
        #expect(p.store.state.innerIndex == 4 && p.ticks.count == 1)
    }

    /// Codex on #1238: during a glide, the album in the middle now (not the glide's end) opens
    /// on a tap, and that tap is the press: the phone's press tap, no store step.
    @Test func aTapOnTheAlbumInTheMiddleDuringAGlideIsThePress() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTapOnTheAlbumInTheMiddleDuringAGlideIsThePress") }

        let p = Phone()
        p.fingers([.flowTap(index: 8)], gap: 0.05)
        let s = p.store.state, now = p.clock.now, middle = s.innerMiddle(at: now)
        #expect(s.innerIndex == 8 && middle < 8 && p.ticks.count == 1)
        #expect(HapticFeel.inputEvent(.flowTap(index: middle), in: s, at: now) == .press)
        #expect(HapticFeel.inputEvent(.flowTap(index: 8), in: s, at: now) == nil)  // still a side cover
        p.fingers([.flowTap(index: middle)], gap: 0)
        #expect(p.store.state.inner.open && p.store.state.innerIndex == middle && p.ticks.count == 1)
    }

    @Test func movesNoFingerMadeAreSilent() async {
        let p = Phone()
        p.fingers([.screenShape(.tall), .screenShape(.wide)])  // a turn
        p.fingers([.flowLift(velocity: 10)])  // a lift with no drag does nothing
        await p.coast()
        #expect(p.ticks.isEmpty)
    }

    @Test func thePressesTapBeforeTheStore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePressesTapBeforeTheStore") }

        let p = Phone()
        let s = p.store.state
        #expect(HapticFeel.inputEvent(.flowTap(index: 4), in: s, at: 100) == .press)  // the middle: opens
        #expect(HapticFeel.inputEvent(.flowTap(index: 5), in: s, at: 100) == nil)  // a side cover: the store's tick
        for press: Action in [.albumClose, .songTap(row: 0), .barPlay, .barSongTap, .transport(.prev),
                              .transport(.playPause), .transport(.next)] {
            #expect(HapticFeel.inputEvent(press, in: s, at: 100) == .press, "\(press)")
        }
        for silent: Action in [.flowDrag(travel: 1), .flowLift(velocity: 0), .pageDrag(progress: 0.5), .pageLift(velocity: -1)] {
            #expect(HapticFeel.inputEvent(silent, in: s, at: 100) == nil, "\(silent)")
        }
        #expect(HapticFeel.inputEvent(.toggleShuffle, in: s, at: 100) == .icon && HapticFeel.inputEvent(.cycleRepeat, in: s, at: 100) == .icon)
        // Upright, the album screen's actions do not come; the front's cover tap taps no press.
        var upright = s
        upright.phoneScreen = .tall
        #expect(!upright.innerShows)
        #expect(HapticFeel.inputEvent(.flowTap(index: 4), in: upright, at: 100) == nil)
        #expect(HapticFeel.inputEvent(.transport(.next), in: upright, at: 100) == nil)
    }
}
