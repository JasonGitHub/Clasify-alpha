import Foundation
import Testing
@testable import ClasifyCore

/// First-run freezes (log only; Jason's OK 16:17 JST 12-19): the named main-actor work in the
/// first run's two longest steps (`MainWork`, `FirstRunFrames.line(notes:)`).
@MainActor @Suite struct MainWorkTests {
    /// A recorder on a clock the test moves.
    final class Clock { var now = 0.0 }
    func recorder(_ clock: Clock) -> MainWork {
        let work = MainWork()
        work.clock = { clock.now }
        work.set(on: true)
        return work
    }

    @Test func offItOnlyRunsTheWork() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offItOnlyRunsTheWork") }

        let work = MainWork()
        var ran = 0
        let value = work.measure("beat") { ran += 1; return 7 }
        #expect(value == 7 && ran == 1)
        #expect(work.spans.isEmpty)
        #expect(!MainWork.shared.on)  // never on outside the phone's first run
    }

    @Test func aStepNamesTheLongestWorkInItAndTheRest() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStepNamesTheLongestWorkInItAndTheRest") }

        let clock = Clock(), work = recorder(clock)
        clock.now = 10.000
        work.measure("send tick") { clock.now += 0.004 }
        clock.now = 10.010
        work.measure("reads") { clock.now += 0.061 }
        clock.now = 10.098
        #expect(work.note(from: 10.000, to: 10.098) == "(reads 61.0 ms, other 33.0 ms)")
        #expect(work.note(from: 10.090, to: 10.120) == "(other 30.0 ms)")
        // A span only partly in the step counts its part.
        #expect(work.note(from: 10.040, to: 10.098) == "(reads 31.0 ms, other 27.0 ms)")
    }

    /// CTO point 2: a send inside the beat counts once; the innermost longest is named.
    @Test func nestedSpansCountOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nestedSpansCountOnce") }

        let clock = Clock(), work = recorder(clock)
        clock.now = 5
        work.measure("beat") {
            clock.now += 0.002
            work.measure(MainWork.send(.tick)) { clock.now += 0.030 }
            clock.now += 0.003
        }
        #expect(work.spans.map(\.parent) == [nil, 0])
        #expect(work.note(from: 5, to: 5.050) == "(send tick 30.0 ms, other 15.0 ms)")
        // The beat's own part is longer than the send in it: the beat is named.
        let c2 = Clock(), w2 = recorder(c2)
        w2.measure("beat") {
            c2.now += 0.020
            w2.measure("send tick") { c2.now += 0.005 }
        }
        #expect(w2.note(from: 0, to: 0.040) == "(beat 20.0 ms, other 15.0 ms)")
    }

    /// CTO point 1: a span is one synchronous part; the wait of an await between two parts is
    /// never in a span (`measure` takes a closure that cannot wait).
    @Test func theWaitOfAnAwaitIsNotNamed() async {
        let clock = Clock(), work = recorder(clock)
        work.measure("reads") { clock.now += 0.010 }
        await Task.yield()
        clock.now += 0.500  // MusicKit answers half a second later
        work.measure("reads") { clock.now += 0.020 }
        #expect(work.spans.count == 2)
        #expect(work.note(from: 0, to: clock.now) == "(reads 20.0 ms, other 500.0 ms)")
    }

    /// CTO point 4: only the case name, never a value.
    @Test func aSendIsNamedByItsCaseOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSendIsNamedByItsCaseOnly") }

        let tracks = [Track(id: "i.secret", title: "A Secret Title", artist: "Someone", duration: 1)]
        let action = Action.tracksLoaded(token: 3, playlist: "applemusic:playlist:p.secret", tracks: tracks)
        #expect(MainWork.send(action) == "send tracksLoaded")
        #expect(MainWork.send(.tick) == "send tick")
        let clock = Clock(), work = recorder(clock)
        work.measure(MainWork.send(action)) { clock.now += 0.050 }
        let note = work.note(from: 0, to: 0.060)
        #expect(note == "(send tracksLoaded 50.0 ms, other 10.0 ms)")
        for secret in ["secret", "Secret", "Someone", "applemusic", "3"] { #expect(!note.contains(secret)) }
    }

    @Test func aNewRunStartsEmptyAndOffKeepsTheSpans() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNewRunStartsEmptyAndOffKeepsTheSpans") }

        let clock = Clock(), work = recorder(clock)
        work.measure("beat") { clock.now += 0.001 }
        work.set(on: false)
        #expect(work.spans.count == 1)  // the exit line still comes after the flow
        work.measure("beat") { clock.now += 0.001 }
        #expect(work.spans.count == 1)
        work.set(on: true)
        #expect(work.spans.isEmpty)
    }

    @Test func pastTheCapNothingIsKept() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) pastTheCapNothingIsKept") }

        let clock = Clock(), work = recorder(clock)
        for _ in 0..<(MainWork.cap + 10) { work.measure("beat") { clock.now += 0.0001 } }
        #expect(work.spans.count == MainWork.cap)
    }

    /// CTO point 3: the cost of a span, on and off (printed for the PR body).
    @Test func theCostOfASpan() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCostOfASpan") }

        let n = 20_000
        let on = MainWork()
        on.set(on: true)
        let off = MainWork()
        var sum = 0
        let offAt = ContinuousClock.now
        for i in 0..<n { off.measure(MainWork.send(.tick)) { sum &+= i } }
        let offTime = ContinuousClock.now - offAt
        let onAt = ContinuousClock.now
        for i in 0..<MainWork.cap { on.measure(MainWork.send(.tick)) { sum &+= i } }
        let onTime = ContinuousClock.now - onAt
        func ns(_ d: Duration, _ count: Int) -> Double {
            (Double(d.components.seconds) * 1e9 + Double(d.components.attoseconds) / 1e9) / Double(count)
        }
        print("first run work cost: on \(Int(ns(onTime, MainWork.cap))) ns a span, off \(Int(ns(offTime, n))) ns a span (\(sum))")
        #expect(ns(onTime, MainWork.cap) < 50_000)
    }

    // MARK: - The frame line

    @Test func theLineHasTheTwoLongestStepsWithTheirWork() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLineHasTheTwoLongestStepsWithTheirWork") }

        let times = [0, 1, 2, 4, 5, 8].map { 10 + Double($0) / 60 }
        let line = FirstRunFrames.line("music", times: times, draws: [], interval: 1.0 / 60, screenMax: 120, lowPower: false,
                                       link: .init(asked: .yes, period: 1.0 / 120, ticks: 6),
                                       notes: ["(reads 40.0 ms, other 10.0 ms)", "(other 33.3 ms)"])
        #expect(line.contains("longest 50.0 ms at +133 ms (reads 40.0 ms, other 10.0 ms), second 33.3 ms at +67 ms (other 33.3 ms), dropped"))
        #expect(FirstRunFrames.longestSteps(times, count: 2) == [4, 2])
        // With no notes the line is as before: the longest step only.
        let plain = FirstRunFrames.line("music", times: times, draws: [], interval: 1.0 / 60, screenMax: 120, lowPower: false,
                                        link: .init(asked: .yes, period: 1.0 / 120, ticks: 6))
        #expect(plain.contains("longest 50.0 ms at +133 ms, dropped"))
        #expect(!plain.contains("second"))
    }

    // MARK: - Smooth moves PR 1: moves, holds and glides

    /// On while a move, hold or glide runs; off `linger` after the last ended; the phone hears each change.
    @Test func aMoveTurnsItOnAndItStaysOnForTheLinger() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aMoveTurnsItOnAndItStaysOnForTheLinger") }

        let clock = Clock(), work = MainWork()
        work.clock = { clock.now }
        @MainActor final class Heard { var values: [Bool] = [] }
        let box = Heard()
        work.onChange = { box.values.append($0) }
        var heard: [Bool] { box.values }
        work.active(false, now: 1)
        #expect(!work.on && heard.isEmpty)
        work.active(true, now: 1)
        #expect(work.on && heard == [true])
        work.measure("send tick") { clock.now += 0.001 }
        work.active(true, now: 1.2)  // still moving
        work.active(false, now: 1.5)  // the move ended
        #expect(work.on)
        work.active(false, now: 1.5 + MainWork.linger - 0.01)
        #expect(work.on && work.spans.count == 1)
        work.active(false, now: 1.5 + MainWork.linger)
        #expect(!work.on && heard == [true, false])
        #expect(work.spans.count == 1)  // the last line can still be written
        work.active(true, now: 9)
        #expect(work.spans.isEmpty && heard == [true, false, true])  // a new time starts empty
    }

    /// The first run and a move each keep it on: one ending does not turn it off.
    @Test func theFirstRunAndAMoveKeepItOnTogether() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFirstRunAndAMoveKeepItOnTogether") }

        let work = MainWork()
        work.clock = { 5 }
        work.set(on: true)
        work.active(true, now: 0)
        work.active(false, now: 0)
        work.active(false, now: 5)
        #expect(work.on)  // the first run still moves
        work.set(on: false)
        #expect(!work.on)
    }

    /// The run loop's spans: a pass ("main tasks") holds a send and the draw; the note names the
    /// three with the most own time, and "other" is the time outside any pass (the main thread slept).
    @Test func aStepNamesTheDrawAndTheMainTasks() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStepNamesTheDrawAndTheMainTasks") }

        let clock = Clock(), work = recorder(clock)
        clock.now = 1.000
        let pass = work.begin("main tasks")
        clock.now += 0.012  // read code between awaits
        work.measure(MainWork.send(.tick)) { clock.now += 0.041 }
        let draw = work.begin("draw")
        clock.now += 0.030
        work.end(draw)
        work.end(pass)
        clock.now = 1.090  // asleep
        #expect(work.note(from: 1.000, to: 1.090, top: 3) == "(send tick 41.0 ms, draw 30.0 ms, main tasks 12.0 ms, other 7.0 ms)")
        #expect(work.note(from: 1.000, to: 1.090) == "(send tick 41.0 ms, other 7.0 ms)")  // the first run's lines: as before
    }

    /// Codex on #1083: a gap is noted at its frame, inside the open run loop pass. The pass
    /// counts up to now, so the finished work in it is named, not "other".
    @Test func anOpenPassCountsUpToNow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOpenPassCountsUpToNow") }

        let clock = Clock(), work = recorder(clock)
        _ = work.begin("main tasks")
        clock.now = 0.050
        work.record("reads:make", from: 0)
        #expect(work.note(from: 0, to: 0.050, top: 3) == "(reads:make 50.0 ms, other 0.0 ms)")
        clock.now = 0.060  // the pass is still open: its own 10 ms after the work counts as main tasks
        #expect(work.note(from: 0, to: 0.060, top: 3) == "(reads:make 50.0 ms, main tasks 10.0 ms, other 0.0 ms)")
    }

    /// `end` closes the span and any span still open inside it; a span not open is left alone.
    @Test func anEndClosesWhatIsOpenInside() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEndClosesWhatIsOpenInside") }

        let clock = Clock(), work = recorder(clock)
        let pass = work.begin("main tasks")
        _ = work.begin("draw")
        clock.now = 0.010
        work.end(pass)
        #expect(work.spans.allSatisfy { $0.end == 0.010 })
        work.end(pass)  // twice: nothing
        work.end(nil)
        #expect(work.spans.count == 2)
        #expect(MainWork().begin("draw") == nil)  // off: no span
    }

    /// At the cap the spans older than the window go, at a span begun with none open (a run
    /// loop pass); the kept spans keep their parents.
    @Test func atTheCapTheOldSpansGoAndParentsStay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) atTheCapTheOldSpansGoAndParentsStay") }

        let clock = Clock(), work = recorder(clock)
        for _ in 0..<(MainWork.cap - 2) { work.measure("beat") { clock.now += 0.0001 } }
        clock.now = 10
        work.measure("beat") { work.measure("draw") { clock.now += 0.001 } }
        #expect(work.spans.count == MainWork.cap)
        work.measure("main tasks") { work.measure("send tick") { clock.now += 0.002 } }
        #expect(work.spans.map(\.kind) == ["beat", "draw", "main tasks", "send tick"])
        #expect(work.spans.map(\.parent) == [nil, 0, nil, 2])
        #expect(work.note(from: 10, to: 10.003, top: 3) == "(send tick 2.0 ms, draw 1.0 ms, other 0.0 ms)")
    }

    /// Builder 2's list builds: a span timed by its caller nests in the open span.
    @Test func aRecordedSpanNestsInTheOpenOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRecordedSpanNestsInTheOpenOne") }

        let clock = Clock(), work = recorder(clock)
        let pass = work.begin("main tasks")
        let start = clock.now
        clock.now += 0.020
        work.record("lists:coverFlow", from: start)
        clock.now += 0.005
        work.end(pass)
        #expect(work.spans.map(\.parent) == [nil, 0])
        #expect(work.note(from: 0, to: 0.025, top: 3) == "(lists:coverFlow 20.0 ms, main tasks 5.0 ms, other 0.0 ms)")
        MainWork().record("lists:albums", from: 0)  // off: nothing
    }

    /// The move line ends with its two longest steps and the work in each.
    @Test func theMoveLineNamesTheWorkInItsSlowSteps() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMoveLineNamesTheWorkInItsSlowSteps") }

        let times = [0, 0.0083, 0.1043, 0.1126, 0.13]
        var asked: [[Double]] = []
        let line = MoveFrames.line("doors open", times: times, screenMax: 120, lowPower: false) { a, b in
            asked.append([a, b])
            return "(send tracksRefreshed \(Int(((b - a) * 1000).rounded())) ms)"
        }
        #expect(line.hasSuffix("low power no; slow steps 96 ms at +104 ms (send tracksRefreshed 96 ms), 17 ms at +130 ms (send tracksRefreshed 17 ms)"))
        #expect(asked == [[0.0083, 0.1043], [0.1126, 0.13]])
        let plain = MoveFrames.line("doors open", times: times, screenMax: 120, lowPower: false)
        #expect(plain.hasSuffix("low power no"))  // no note: as before
    }

    /// The Cover Flow gaps line names the work in its two longest late gaps, asked when each ends.
    @Test func theGapsLineNamesTheWorkInTheLateGaps() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theGapsLineNamesTheWorkInTheLateGaps") }

        let probe = CoverFlowGlideProbe()
        var asked: [[Double]] = []
        probe.note = { a, b in
            asked.append([a, b])
            return "(main tasks \(Int(((b - a) * 1000).rounded())) ms)"
        }
        let period = 1.0 / 120
        probe.frame(at: 0, covers: 15)
        _ = probe.tick(at: 0.001, period: period)
        probe.frame(at: 0.008, covers: 15)
        _ = probe.tick(at: 0.009, period: period)
        _ = probe.tick(at: 0.2, period: period)  // late: the main thread was busy
        probe.frame(at: 0.2, covers: 15)  // 192 ms gap
        _ = probe.tick(at: 0.21, period: period)
        probe.frame(at: 0.21, covers: 15)  // 10 ms: not slow, not asked
        #expect(asked == [[0.008, 0.2]])
        #expect(probe.glide.gapsLine()?.hasSuffix(
            "no ticks 0; late gaps 192 ms (main tasks 192 ms) [link ticks 2 of 23, largest step 191 ms, covers landed 0 (0.0 MB)]") == true)
    }

    /// Gap fields (CTO 12-20, build 150: "late gaps 367 ms (... other 179.3 ms)"): each named late
    /// gap also says how many display ticks came of those the gap should have had, the largest step
    /// between two ticks, and the covers that landed in it with their decoded MB (new textures).
    @Test func aLateGapSaysWhichTicksCameAndWhatLandedInIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLateGapSaysWhichTicksCameAndWhatLandedInIt") }

        let probe = CoverFlowGlideProbe()
        probe.note = { _, _ in "(main idle 179 ms, other 0.0 ms)" }
        let period = 1.0 / 120
        probe.frame(at: 0, covers: 15)
        _ = probe.tick(at: 0.001, period: period)
        probe.frame(at: 0.008, covers: 15)
        _ = probe.tick(at: 0.009, period: period)
        probe.loadLanded(at: 0.05, bytes: 1_750_000)  // in the gap
        probe.loadLanded(at: 0.1, bytes: 1_750_000)  // in the gap
        _ = probe.tick(at: 0.1, period: period)
        _ = probe.tick(at: 0.2, period: period)
        probe.frame(at: 0.2, covers: 15)  // 192 ms gap
        probe.loadLanded(at: 0.205, bytes: 360_000)  // after it
        _ = probe.tick(at: 0.21, period: period)
        probe.frame(at: 0.21, covers: 15)
        #expect(probe.glide.gapsLine()?.hasSuffix(
            "late gaps 192 ms (main idle 179 ms, other 0.0 ms) [link ticks 3 of 23, largest step 100 ms, covers landed 2 (3.5 MB)]") == true)
    }
}
