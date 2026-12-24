import Testing
@testable import ClasifyCore

/// CLA-336 (log only; Jason "3 ok" 15:42 JST 12-15): one play log line per finger gesture on
/// Cover Flow, so a "no tap" he feels can be matched with what the app asked for.
@Suite struct FlowGestureLogTests {
    /// Twelve albums on the phone's Cover Flow, the middle one 5.
    func phoneCovers() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        s.service = .appleMusic; s.words = .appleMusic
        let songs = (0..<12).map { i in
            Track(id: "t\(i)", title: "t\(i)", artist: "a", duration: 100, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: "Album \(String(UnicodeScalar(UInt8(65 + i))))"))
        }
        s.library = [Playlist(id: s.albumsList, name: "", tracks: songs)]
        s.loadedTracks = [s.albumsList]
        s.songsScope = .libraryOnly
        s.coverFlowShows = .albumsOnly
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        s.top.sel = 5
        return s
    }

    /// Runs `action` through the reducer and the log, as `Store.send` does: `ticked` says
    /// whether the store sent its tick for a step (not cut by the 25 ms cap), `taps` how many
    /// haptic taps the phone asked for in it.
    func run(_ log: inout FlowGestureLog, _ s: inout AppState, _ action: Action, at now: Double,
             ticked: Bool = true, taps: Int? = nil) -> [String] {
        let before = s
        _ = reduceDeep(&s, action, Dependencies(now: { now }, random: { _ in 0 }))
        let moved = Store.flowMoved(from: before, to: s)
        for _ in 0..<(taps ?? (moved && ticked ? 1 : 0)) { log.tapped() }
        return log.record(action, from: before, to: s, moved: moved, ticked: moved && ticked, now: now)
    }

    @Test func theLineGivesCountsAndNumbersOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLineGivesCountsAndNumbersOnly") }

        #expect(FlowGestureLog.line(travel: 0.4249, end: "snap", steps: 0, ticks: 0, taps: 0, cut: 0, seconds: 0.613)
            == "flow gesture: travel 0.42, end snap, steps 0, ticks 0, taps 0, cut by 25 ms 0, 0.61 s")
    }

    /// A slow swipe under half a cover: the strip springs back, no step, no tick.
    @Test func aSwipeUnderHalfACoverHasNoStep() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSwipeUnderHalfACoverHasNoStep") }

        var log = FlowGestureLog(), s = phoneCovers()
        #expect(run(&log, &s, .flowDrag(travel: 0), at: 10).isEmpty)
        #expect(run(&log, &s, .flowDrag(travel: -0.3), at: 10.2).isEmpty)
        #expect(run(&log, &s, .flowDrag(travel: -0.42), at: 10.4).isEmpty)
        #expect(run(&log, &s, .flowLift(velocity: 0), at: 10.61).isEmpty)  // may still be a tap
        #expect(run(&log, &s, .wheel(0), at: 11) == [
            "flow gesture: travel 0.42, end snap, steps 0, ticks 0, taps 0, cut by 25 ms 0, 0.61 s",
        ])
    }

    /// A slow swipe over two covers: two steps, one cut by the 25 ms cap, one haptic dropped.
    @Test func aSlowSwipeCountsStepsTicksTapsAndCuts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSlowSwipeCountsStepsTicksTapsAndCuts") }

        var log = FlowGestureLog(), s = phoneCovers()
        _ = run(&log, &s, .flowDrag(travel: 0), at: 10)
        _ = run(&log, &s, .flowDrag(travel: -0.6), at: 10.3, taps: 0)  // a tick the phone did not tap
        _ = run(&log, &s, .flowDrag(travel: -1.6), at: 10.31, ticked: false)  // cut by the cap
        #expect(s.top.sel == 7)
        #expect(run(&log, &s, .flowLift(velocity: 0), at: 10.5) == [
            "flow gesture: travel 1.60, end snap, steps 2, ticks 1, taps 0, cut by 25 ms 1, 0.50 s",
        ])
    }

    /// A tap on a side cover: the drag's down and lift, then the tap's step. One line, "tap".
    @Test func aTapOnASideCoverIsOneLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTapOnASideCoverIsOneLine") }

        var log = FlowGestureLog(), s = phoneCovers()
        _ = run(&log, &s, .flowDrag(travel: 0), at: 10)
        #expect(run(&log, &s, .flowLift(velocity: 0), at: 10.08).isEmpty)
        #expect(run(&log, &s, .flowTap(index: 6), at: 10.08) == [
            "flow gesture: travel 0.00, end tap, steps 1, ticks 1, taps 1, cut by 25 ms 0, 0.08 s",
        ])
    }

    /// A flick: a coast, one step per cover, the line at its last step.
    @Test func aFlickEndsAtTheCoastsLastStep() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFlickEndsAtTheCoastsLastStep") }

        var log = FlowGestureLog(), s = phoneCovers()
        _ = run(&log, &s, .flowDrag(travel: 0), at: 10)
        _ = run(&log, &s, .flowDrag(travel: 0.2), at: 10.05)
        #expect(run(&log, &s, .flowLift(velocity: 12), at: 10.1).isEmpty)
        guard case .coast(let coast, _, let token)? = s.flowGesture else { Issue.record("a coast"); return }
        var lines: [String] = []
        for (i, c) in coast.crossings.enumerated() {
            lines += run(&log, &s, .flowStep(token: token, last: false), at: 10.1 + c.time)
            #expect(lines.isEmpty, "step \(i)")
        }
        lines += run(&log, &s, .flowStep(token: token, last: true), at: 10.1 + coast.duration)
        let steps = coast.crossings.count
        #expect(lines.count == 1)
        #expect(lines.first?.hasPrefix("flow gesture: travel 0.20, end coast, steps \(steps), ticks \(steps), taps \(steps), cut by 25 ms 0, ") == true)
    }

    /// A finger that catches a coast ends that gesture ("caught") and starts the next one.
    @Test func aFingerThatCatchesACoastEndsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFingerThatCatchesACoastEndsIt") }

        var log = FlowGestureLog(), s = phoneCovers()
        _ = run(&log, &s, .flowDrag(travel: 0), at: 10)
        _ = run(&log, &s, .flowLift(velocity: 12), at: 10.1)
        let lines = run(&log, &s, .flowDrag(travel: 0), at: 10.15)
        #expect(lines.count == 1 && lines.first?.contains("end caught") == true)
    }

    /// The store writes the line to the play log, with the phone's taps from `flowTapped`.
    @MainActor @Test func theStoreWritesTheLineWithThePhonesTaps() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreWritesTheLineWithThePhonesTaps") }

        let library = FakeLibrary()
        library.words = .appleMusic
        let store = Store(player: FakePlayer(), library: library, state: phoneCovers(),
                          env: Dependencies(now: { 10 }, random: { _ in 0 }), platform: .phone)
        let log = PlayLog()
        log.start()
        store.playLog = log
        store.onFlowTick = { [weak store] in store?.flowTapped() }
        store.send(.flowDrag(travel: 0))
        store.send(.flowLift(velocity: 0))
        store.send(.flowTap(index: 6))
        #expect(log.text.contains("flow gesture: travel 0.00, end tap, steps 1, ticks 1, taps 1, cut by 25 ms 0, 0.00 s"))
    }
}
