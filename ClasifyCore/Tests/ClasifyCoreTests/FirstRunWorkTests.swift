import Foundation
import Testing
@testable import ClasifyCore

/// First-run freezes (log only; Jason's OK 16:17 JST 12-19): the named main-actor work in the
/// first run's two longest steps (`FirstRunWork`, `FirstRunFrames.line(notes:)`).
@MainActor @Suite struct FirstRunWorkTests {
    /// A recorder on a clock the test moves.
    final class Clock { var now = 0.0 }
    func recorder(_ clock: Clock) -> FirstRunWork {
        let work = FirstRunWork()
        work.clock = { clock.now }
        work.set(on: true)
        return work
    }

    @Test func offItOnlyRunsTheWork() {
        let work = FirstRunWork()
        var ran = 0
        let value = work.measure("beat") { ran += 1; return 7 }
        #expect(value == 7 && ran == 1)
        #expect(work.spans.isEmpty)
        #expect(!FirstRunWork.shared.on)  // never on outside the phone's first run
    }

    @Test func aStepNamesTheLongestWorkInItAndTheRest() {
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
        let clock = Clock(), work = recorder(clock)
        clock.now = 5
        work.measure("beat") {
            clock.now += 0.002
            work.measure(FirstRunWork.send(.tick)) { clock.now += 0.030 }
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
        let tracks = [Track(id: "i.secret", title: "A Secret Title", artist: "Someone", duration: 1)]
        let action = Action.tracksLoaded(token: 3, playlist: "applemusic:playlist:p.secret", tracks: tracks)
        #expect(FirstRunWork.send(action) == "send tracksLoaded")
        #expect(FirstRunWork.send(.tick) == "send tick")
        let clock = Clock(), work = recorder(clock)
        work.measure(FirstRunWork.send(action)) { clock.now += 0.050 }
        let note = work.note(from: 0, to: 0.060)
        #expect(note == "(send tracksLoaded 50.0 ms, other 10.0 ms)")
        for secret in ["secret", "Secret", "Someone", "applemusic", "3"] { #expect(!note.contains(secret)) }
    }

    @Test func aNewRunStartsEmptyAndOffKeepsTheSpans() {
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
        let clock = Clock(), work = recorder(clock)
        for _ in 0..<(FirstRunWork.cap + 10) { work.measure("beat") { clock.now += 0.0001 } }
        #expect(work.spans.count == FirstRunWork.cap)
    }

    /// CTO point 3: the cost of a span, on and off (printed for the PR body).
    @Test func theCostOfASpan() {
        let n = 20_000
        let on = FirstRunWork()
        on.set(on: true)
        let off = FirstRunWork()
        var sum = 0
        let offAt = ContinuousClock.now
        for i in 0..<n { off.measure(FirstRunWork.send(.tick)) { sum &+= i } }
        let offTime = ContinuousClock.now - offAt
        let onAt = ContinuousClock.now
        for i in 0..<FirstRunWork.cap { on.measure(FirstRunWork.send(.tick)) { sum &+= i } }
        let onTime = ContinuousClock.now - onAt
        func ns(_ d: Duration, _ count: Int) -> Double {
            (Double(d.components.seconds) * 1e9 + Double(d.components.attoseconds) / 1e9) / Double(count)
        }
        print("first run work cost: on \(Int(ns(onTime, FirstRunWork.cap))) ns a span, off \(Int(ns(offTime, n))) ns a span (\(sum))")
        #expect(ns(onTime, FirstRunWork.cap) < 50_000)
    }

    // MARK: - The frame line

    @Test func theLineHasTheTwoLongestStepsWithTheirWork() {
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
}
