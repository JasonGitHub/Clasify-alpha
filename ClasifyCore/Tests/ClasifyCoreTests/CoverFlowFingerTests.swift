import Synchronization
import Testing
@testable import ClasifyCore

/// CLA-306: a finger on the iPhone's Cover Flow strip: `.flowDrag`, `.flowLift`, `.flowTap`,
/// `.flowStep`, and the store's coast steps and ticks.
@Suite struct CoverFlowFingerTests {
    /// The phone's Cover Flow on ten albums, the middle one (5) in the middle.
    func phoneCovers() -> AppState {
        var s = withCoverFlow(tenAlbums)
        s.platform = .phone
        send(&s, .select, now: 150)
        #expect(s.top.screen == .coverFlow && s.top.sel == 5)
        return s
    }

    func onPanel(_ s: AppState) -> Bool {
        if case .albumPanel = s.top.screen { true } else { false }
    }

    @Test func onlyThePhoneHasTheSwipe() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasTheSwipe") }

        #expect(Features(.phone).coverFlowSwipe)
        #expect(!Features(.mac).coverFlowSwipe && !Features(.macStore).coverFlowSwipe)
        var s = withCoverFlow(tenAlbums)
        send(&s, .select, now: 150)
        send(&s, .flowDrag(travel: 0), .flowDrag(travel: 2), now: 151)
        #expect(s.top.sel == 5 && s.flowGesture == nil)  // the Mac: nothing
    }

    @Test func theFingersActionsAreInputAndTheCoastStepIsNot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFingersActionsAreInputAndTheCoastStepIsNot") }

        #expect(Action.flowDrag(travel: 0).isUserInput && Action.flowLift(velocity: 0).isUserInput)
        #expect(Action.flowTap(index: 0).isUserInput && !Action.flowStep(token: 1, last: false).isUserInput)
        var s = phoneCovers()
        send(&s, .flowDrag(travel: 0), now: 160)
        #expect(s.lastInputAt == 160)  // the idle time to Now Playing starts again
    }

    @Test func aDragMovesTheStripAndTheMiddleCoverFollows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDragMovesTheStripAndTheMiddleCoverFollows") }

        var s = phoneCovers()
        s.letterUntil = 999  // a big letter shows: a swipe hides it
        send(&s, .flowDrag(travel: 0), .flowDrag(travel: 2.3), now: 160)
        #expect(s.flowShownPos(at: 160) == 2.7)
        #expect(s.top.sel == 3 && s.coverFlowAlbum == s.coverFlowAlbums[3].id && s.letterUntil == 0)
        send(&s, .flowDrag(travel: 9), now: 161)
        #expect(s.flowShownPos(at: 161) == 0 && s.top.sel == 0)  // the first cover stops it
    }

    @Test func aSlowLiftSnapsToTheNearestCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSlowLiftSnapsToTheNearestCover") }

        var s = phoneCovers()
        let fx = send(&s, .flowDrag(travel: 0), .flowDrag(travel: 2.3), .flowLift(velocity: -1), now: 160)
        #expect(s.flowGesture == nil && s.top.sel == 3 && fx.isEmpty)  // 2.7 - 0.12 = 2.58
    }

    @Test func aFlickCoastsOneStepPerCover() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFlickCoastsOneStepPerCover") }

        var s = phoneCovers()
        let fx = send(&s, .flowDrag(travel: 0), .flowDrag(travel: -0.5), .flowLift(velocity: 12), now: 160)
        guard case .coast(let coast, let at, let token)? = s.flowGesture else { Issue.record("a coast"); return }
        #expect(at == 160 && coast.target == 9)  // it stops at the last cover
        #expect(fx == [.flowSteps(token: token, times: coast.crossings.map(\.time) + [coast.duration])])
        let steps = coast.crossings.count
        send(&s, .flowStep(token: token + 1, last: true), now: 160.1)  // a step of another coast: nothing
        #expect(s.top.sel == 6 - 0)  // 5.5 rounds to 6 at the drag
        for i in 1...steps {
            send(&s, .flowStep(token: token, last: false), now: 160 + coast.crossings[i - 1].time)
            #expect(s.top.sel == min(6 + i, 9))
        }
        #expect(s.flowGesture != nil)  // it eases on until its end
        send(&s, .flowStep(token: token, last: true), now: 160 + coast.duration)
        #expect(s.flowGesture == nil && s.top.sel == 9)
    }

    /// CTO on #878: the last step ends the coast on its cover, also when a crossing step was missing.
    @Test func theLastStepEndsTheCoastOnItsCoverEvenWithAStepMissing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLastStepEndsTheCoastOnItsCoverEvenWithAStepMissing") }

        var s = phoneCovers()
        send(&s, .flowDrag(travel: 0), .flowLift(velocity: 12), now: 160)
        guard case .coast(let coast, _, let token)? = s.flowGesture else { Issue.record("a coast"); return }
        for c in coast.crossings.dropLast() { send(&s, .flowStep(token: token, last: false), now: 160 + c.time) }
        #expect(s.top.sel == coast.target - 1)
        send(&s, .flowStep(token: token, last: true), now: 160 + coast.duration)
        #expect(s.flowGesture == nil && s.top.sel == coast.target)
    }

    /// The crossings are always as many as the covers between the start and the end.
    @Test func aCoastHasOneCrossingPerCoverForManyStartsAndSpeeds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoastHasOneCrossingPerCoverForManyStartsAndSpeeds") }

        for count in [2, 3, 10, 200] {
            for start in stride(from: 0.0, through: Double(count - 1), by: 0.17) {
                for v in stride(from: -60.0, through: 60.0, by: 0.7) {
                    guard case .coast(let coast) = CoverFlowSwipe.release(pos: start, velocity: v, count: count) else { continue }
                    let crossings = coast.crossings
                    #expect(crossings.count == abs(coast.target - Int(start.rounded())), "start \(start) v \(v) count \(count)")
                    #expect(zip(crossings, crossings.dropFirst()).allSatisfy { $0.time <= $1.time })
                }
            }
        }
    }

    @Test func aFingerCatchesACoastAndItsTapOnlyStopsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFingerCatchesACoastAndItsTapOnlyStopsIt") }

        var s = phoneCovers()
        send(&s, .flowDrag(travel: 0), .flowLift(velocity: -15), now: 160)
        guard case .coast(let coast, _, _)? = s.flowGesture else { Issue.record("a coast"); return }
        send(&s, .flowDrag(travel: 0), now: 160.1)
        guard case .drag(let start, 0)? = s.flowGesture else { Issue.record("the finger holds it"); return }
        #expect(abs(start - coast.pos(at: 0.1)) < 1e-9)  // it stops where it is
        #expect(s.top.sel == Int(start.rounded()))
        let caught = s.top.sel
        send(&s, .flowLift(velocity: 0), .flowTap(index: caught), now: 160.2)
        #expect(s.top.screen == .coverFlow && s.top.sel == caught)  // no panel: the tap only stopped it
        send(&s, .flowTap(index: caught), now: 161)
        #expect(onPanel(s))  // the next tap is a tap
    }

    @Test func aTapOnASideCoverBringsItToTheMiddleAndOnTheMiddleOpensItsPanel() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTapOnASideCoverBringsItToTheMiddleAndOnTheMiddleOpensItsPanel") }

        var s = phoneCovers()
        send(&s, .flowTap(index: 7), now: 160)
        #expect(s.top.sel == 7 && s.top.screen == .coverFlow)
        send(&s, .flowTap(index: 7), now: 161)
        #expect(onPanel(s))  // as the center press
        send(&s, .flowDrag(travel: 0), .flowTap(index: 3), now: 162)
        #expect(onPanel(s) && s.flowGesture == nil)  // no touch on the panel
    }

    @Test func anotherInputEndsACoastWhereItIs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anotherInputEndsACoastWhereItIs") }

        var s = phoneCovers()
        send(&s, .flowDrag(travel: 0), .flowLift(velocity: 15), now: 160)
        #expect(s.flowGesture != nil)
        send(&s, .wheel(1), now: 160.05)
        #expect(s.flowGesture == nil)
    }

    /// The fake clock moves on by each wait. Locked, as the store's step task and the test read it.
    final class FakeClock: Sendable {
        let time = Mutex(150.0)
        var now: Double { time.withLock { $0 } }
        func wait(_ seconds: Double) { time.withLock { $0 += seconds } }
    }

    @MainActor @Test func theStoreSendsOneStepPerCrossingAndTicksAtMostEvery25ms() async throws {
        let clock = FakeClock()
        var env = Dependencies(now: { clock.now }, random: { _ in 0 })
        env.sleep = { clock.wait($0) }
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: phoneCovers(), env: env, platform: .phone)
        var ticks: [Double] = [], moves = 0, wheelSteps = 0
        // Jason 12:08 JST 12-15: the finger's covers tick (`onFlowTick`: one click and tap per
        // cover, at most every 25 ms), never as a wheel step (`onWheelStep`).
        store.onFlowTick = { ticks.append(clock.now) }
        store.onWheelStep = { wheelSteps += 1 }
        store.onFlowMoved = { moves += 1 }
        store.send(.flowDrag(travel: 0))
        store.send(.flowLift(velocity: -40))  // a long flick to the first cover
        guard case .coast(let coast, let at, _)? = store.state.flowGesture else { Issue.record("a coast"); return }
        await store.flowStepper?.value
        #expect(store.state.top.sel == 0 && store.state.flowGesture == nil)
        #expect(moves == coast.crossings.count)  // one step per cover, each starts the loads
        // Each step came at its time on the fake clock.
        #expect(abs(clock.now - (at + coast.duration)) < 1e-9)  // the last step at its end
        // Ticks: the steps at least 25 ms after the last tick.
        var expected: [Double] = [], last = -Double.infinity
        for c in coast.crossings where at + c.time - last >= Store.flowTickGap {
            last = at + c.time
            expected.append(last)
        }
        #expect(ticks.count == expected.count && ticks.count <= coast.crossings.count)
        #expect(wheelSteps == 0)  // the per-cover click comes only through `onFlowTick`
    }

    @MainActor @Test func theStoreStopsTheStepsWhenAFingerCatchesTheCoast() async {
        let clock = FakeClock()
        var env = Dependencies(now: { clock.now }, random: { _ in 0 })
        nonisolated(unsafe) var store: Store?  // set before the first wait; read on the main actor only
        env.sleep = { _ in
            clock.wait(0.05)
            await MainActor.run { if store?.state.flowGesture.map({ if case .coast = $0 { true } else { false } }) == true { store?.send(.flowDrag(travel: 0)) } }
        }
        store = Store(player: FakePlayer(), library: FakeLibrary(), state: phoneCovers(), env: env, platform: .phone)
        store?.send(.flowDrag(travel: 0))
        store?.send(.flowLift(velocity: 20))
        guard case .coast(let coast, _, _)? = store?.state.flowGesture else { Issue.record("a coast"); return }
        await store?.flowStepper?.value
        // The finger came down in the first wait (50 ms in): no step came after it.
        guard case .drag(let start, _)? = store?.state.flowGesture else { Issue.record("the finger holds the strip"); return }
        #expect(abs(start - coast.pos(at: 0.05)) < 1e-9 && store?.state.top.sel == Int(start.rounded()))
    }
}

/// CLA-306 + CLA-226 (CTO on #878): on the dark screen, a finger that comes down on the Cover
/// Flow strip, drags, lifts and taps only lights the screen: `WakeGate` drops the rest of that
/// touch, as the phone shell (`PhoneModel.send`) asks it for each input.
@Suite struct CoverFlowFingerDarkTests {
    @Test func aWakingTouchOnTheStripOnlyLightsTheScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aWakingTouchOnTheStripOnlyLightsTheScreen") }

        var s = withCoverFlow(tenAlbums)
        s.platform = .phone
        send(&s, .select, now: 150)
        s.keepScreenOn = true
        s.backlightDark = true
        var gate = WakeGate()
        /// What the phone shell does with one input at `now`.
        func input(_ action: Action, at now: Double) {
            switch gate.verdict(userInput: action.isUserInput, dark: s.backlightDark, at: now) {
            case .drop: return
            case .wake: send(&s, .wake, now: now)
            case .pass: send(&s, action, now: now)
            }
        }
        if gate.touchBegan(dark: s.backlightDark) { send(&s, .wake, now: 160) }  // the finger comes down
        #expect(!s.backlightDark)
        for (i, travel) in [0, 0.4, 1.2, 2.5].enumerated() { input(.flowDrag(travel: travel), at: 160 + Double(i) * 0.02) }
        input(.flowLift(velocity: 9), at: 160.1)
        gate.lifted(at: 160.1)
        input(.flowTap(index: 7), at: 160.12)  // SwiftUI's tap, after the lift
        #expect(s.top.screen == .coverFlow && s.top.sel == 5 && s.flowGesture == nil)
    }
}
