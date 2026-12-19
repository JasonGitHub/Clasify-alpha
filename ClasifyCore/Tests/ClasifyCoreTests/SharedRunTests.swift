import Testing
@testable import ClasifyCore

/// CLA-377: the All list's reread runs once for asks that come together (the build 145 log had
/// two side by side, each clearing the playlist reads under the other).
@MainActor
struct SharedRunTests {
    private static func gate() -> (AsyncStream<Void>, AsyncStream<Void>.Continuation) {
        AsyncStream<Void>.makeStream()
    }

    private static func waitStarted(_ run: SharedRun<Int>, _ n: Int) async {
        for _ in 0..<10_000 where run.startedCount < n { await Task.yield() }
    }

    private static func waitJoined(_ run: SharedRun<Int>, _ n: Int) async {
        for _ in 0..<10_000 where run.joinedCount < n { await Task.yield() }
    }

    /// Counts how often the work ran.
    @MainActor private final class Counter { var runs = 0 }

    @Test func twoAsksTogetherStartOneRunAndGetTheSameAnswer() async {
        let shared = SharedRun<Int>()
        let counter = Counter()
        let (open, opener) = Self.gate()
        let work: @MainActor @Sendable () async -> Int? = {
            counter.runs += 1
            for await _ in open { break }
            return counter.runs * 10
        }
        let first = Task { await shared.run(work) }
        await Self.waitStarted(shared, 1)
        let joins = Counter()
        let second = Task { await shared.run(work, joined: { joins.runs += 1 }) }
        await Self.waitJoined(shared, 1)
        opener.finish()
        #expect(await first.value == 10)
        #expect(await second.value == 10)
        #expect(counter.runs == 1)
        #expect(joins.runs == 1)
    }

    @Test func anAskAfterTheRunEndedStartsANewRun() async {
        let shared = SharedRun<Int>()
        #expect(await shared.run({ 1 }) == 1)
        #expect(await shared.run({ 2 }) == 2)
        #expect(shared.startedCount == 2)
        #expect(shared.joinedCount == 0)
    }

    @Test func anAskAfterAChangeStartsANewRun() async {
        let shared = SharedRun<Int>()
        let (open, opener) = Self.gate()
        let old = Task { await shared.run({ for await _ in open { break }; return 1 }) }
        await Self.waitStarted(shared, 1)
        shared.changed()
        #expect(await shared.run({ 2 }) == 2)
        #expect(shared.startedCount == 2)
        opener.finish()
        #expect(await old.value == 1)  // the old run still ends for those that wait on it
    }

    @Test func anOldRunThatEndsDoesNotClearANewerOne() async {
        let shared = SharedRun<Int>()
        let (oldGate, openOld) = Self.gate()
        let (newGate, openNew) = Self.gate()
        let old = Task { await shared.run({ for await _ in oldGate { break }; return 1 }) }
        await Self.waitStarted(shared, 1)
        shared.changed()
        let newer = Task { await shared.run({ for await _ in newGate { break }; return 2 }) }
        await Self.waitStarted(shared, 2)
        openOld.finish()
        #expect(await old.value == 1)
        // The newer run still runs: an ask now joins it and does not start a third one.
        let joiner = Task { await shared.run({ 3 }) }
        await Self.waitJoined(shared, 1)
        openNew.finish()
        #expect(await newer.value == 2)
        #expect(await joiner.value == 2)
        #expect(shared.startedCount == 2)
    }

    @Test func anAskAfterALogOutStartsANewRun() async {
        let shared = SharedRun<Int>()
        let (open, opener) = Self.gate()
        let old = Task { await shared.run({ for await _ in open { break }; return 1 }) }
        await Self.waitStarted(shared, 1)
        shared.reset()
        #expect(await shared.run({ 2 }) == 2)
        #expect(shared.joinedCount == 0)
        opener.finish()
        _ = await old.value
    }

    @Test func aFailedRunGivesNilToEveryJoinerAndItsWorkRunsOnce() async {
        let shared = SharedRun<Int>()
        let counter = Counter()  // stands for `failures[all]` being set
        let (open, opener) = Self.gate()
        let work: @MainActor @Sendable () async -> Int? = {
            for await _ in open { break }
            counter.runs += 1
            return nil
        }
        let first = Task { await shared.run(work) }
        await Self.waitStarted(shared, 1)
        let second = Task { await shared.run(work) }
        let third = Task { await shared.run(work) }
        await Self.waitJoined(shared, 2)
        opener.finish()
        #expect(await first.value == nil)
        #expect(await second.value == nil)
        #expect(await third.value == nil)
        #expect(counter.runs == 1)
        #expect(await shared.run({ 4 }) == 4)  // a failed run is not kept
    }
}
