import Testing
@testable import ClasifyCore

/// CLA-202: Cover Flow covers that came only later. A fake read and a fake sleep count the
/// tries and the waits; nothing touches the network.
@MainActor
struct RetryTests {
    struct Failed: Error {}

    /// Counts the tries and the waits. `failures` tries throw before one works.
    final class FakeRead {
        var failures: Int
        var tries = 0
        var waits: [Duration] = []
        init(failures: Int) { self.failures = failures }
        func read() throws -> String {
            tries += 1
            if tries <= failures { throw Failed() }
            return "songs"
        }
    }

    @Test func aReadThatWorksIsTriedOnceWithNoWait() async {
        let fake = FakeRead(failures: 0)
        let value = await Retry.value(sleep: { fake.waits.append($0) }) { try fake.read() }
        #expect(value == "songs")
        #expect(fake.tries == 1)
        #expect(fake.waits.isEmpty)
    }

    @Test func aFailedBatchTriesAgainAfter1sThen3s() async {
        let fake = FakeRead(failures: 2)
        let value = await Retry.value(sleep: { fake.waits.append($0) }) { try fake.read() }
        #expect(value == "songs")
        #expect(fake.tries == 3)
        #expect(fake.waits == [.seconds(1), .seconds(3)])
    }

    @Test func aBatchThatStillFailsGivesNilAfter3Tries() async {
        let fake = FakeRead(failures: 10)
        let value = await Retry.value(sleep: { fake.waits.append($0) }) { try fake.read() }
        #expect(value == nil)
        #expect(fake.tries == 3)  // the first try and 2 more, never a loop
        #expect(fake.waits == [.seconds(1), .seconds(3)])
    }

    @Test func anUnreachableCatalogWaitsOncePerCallNotOncePerBatch() async {
        var tries: [Int] = [], waits: [Duration] = []
        let read = await Retry.batches(Array(0..<50), sleep: { waits.append($0) }) { (batch: Int) -> Int in
            tries.append(batch)
            throw Failed()
        }
        #expect(read.values.isEmpty)
        #expect(read.failed)
        #expect(waits == [.seconds(1), .seconds(3)])  // the first batch only
        #expect(tries.count == 3 + 49)  // the first batch 3 times, the others once
    }

    @Test func batchesKeepTheirOrderAndSkipTheOneThatFails() async {
        var waits: [Duration] = [], tried: [Int: Int] = [:]
        let read = await Retry.batches([1, 2, 3, 4], sleep: { waits.append($0) }) { (batch: Int) -> Int in
            tried[batch, default: 0] += 1
            if batch == 2 { throw Failed() }  // fails for good
            if batch == 4 && tried[4] == 1 { throw Failed() }  // a later short failure: one try only
            return batch * 10
        }
        #expect(read.values == [10, 30])
        #expect(read.failed)
        #expect(tried == [1: 1, 2: 3, 3: 1, 4: 1])
        #expect(waits == [.seconds(1), .seconds(3)])
    }

    @Test func batchesThatWorkGiveAllValuesAndNoFailure() async {
        var waits: [Duration] = []
        let read = await Retry.batches([1, 2], sleep: { waits.append($0) }) { $0 * 2 }
        #expect(read.values == [2, 4])
        #expect(!read.failed)
        #expect(waits.isEmpty)
    }

    // CLA-314: each batch's tries reach the log line, with their errors in order.
    @Test func eachBatchReportsItsTriesAndErrors() async {
        var reports: [Int: [Retry.Try]] = [:], calls: [Int: Int] = [:]
        _ = await Retry.batches([1, 2], sleep: { _ in }, tried: { reports[$0] = $1 }) { (batch: Int) -> Int in
            calls[batch, default: 0] += 1
            if batch == 1 && calls[1]! < 3 { throw Failed() }
            return batch
        }
        #expect(reports[0]?.count == 3)
        #expect(reports[0]?.map { $0.error != nil } == [true, true, false])
        #expect(reports[1]?.count == 1)
        #expect(reports[1]?.first?.error == nil)
    }

    @Test func aQuickBatchWithOneTryGivesNoLine() {
        let line = Retry.batchLine(index: 0, count: 2, tries: [.init(ms: 1000, error: nil)], kind: { _ in "x" })
        #expect(line == nil)
    }

    @Test func aSlowBatchGivesItsTimeWithNoError() {
        let line = Retry.batchLine(index: 1, count: 2, tries: [.init(ms: 6001, error: nil)], kind: { _ in "x" })
        #expect(line == "catalog batch 2 of 2: tries 1, ms per try 6001, no error")
    }

    @Test func aRetriedBatchGivesEachTryAndEachErrorKind() {
        let tries: [Retry.Try] = [.init(ms: 900, error: Failed()), .init(ms: 120, error: Failed()), .init(ms: 300, error: nil)]
        let line = Retry.batchLine(index: 0, count: 1, tries: tries, kind: { _ in "Domain 7" })
        #expect(line == "catalog batch 1 of 1: tries 3, ms per try 900/120/300, errors Domain 7; Domain 7")
    }

    @Test func theLibraryAsksForOneRereadAfter30s() {
        #expect(Retry.rereadAfter == .seconds(30))
    }

    @Test func aCoverWaits5sAfterTheFirstFailureAnd30sAfterTheSecond() {
        #expect(Retry.coverWait(failures: 0) == .zero)
        #expect(Retry.coverWait(failures: 1) == .seconds(5))
        #expect(Retry.coverWait(failures: 2) == .seconds(30))
        #expect(Retry.coverWait(failures: 7) == .seconds(30))
    }

    // MARK: Four requests at a time (#1425)

    /// A fake catalog that answers after some turns, the first of a group last. `atMost`: it
    /// refuses a request that comes while so many others run.
    @MainActor final class FakeCatalog {
        var running = 0, most = 0, asked: [Int] = [], waits: [Duration] = []
        var atMost = Int.max, broken: Set<Int> = []
        func read(_ batch: Int) async throws -> Int {
            asked.append(batch)
            running += 1
            defer { running -= 1 }
            most = max(most, running)
            let refused = running > atMost
            for _ in 0..<(20 - batch) { await Task.yield() }
            if refused || broken.contains(batch) { throw Failed() }
            return batch * 10
        }
    }

    private func readAtOnce(_ count: Int, _ fake: FakeCatalog) async -> (values: [Int], failed: Bool, tries: [Int: Int]) {
        var tries: [Int: Int] = [:]
        let read = await Retry.batches(Array(0..<count), atOnce: 4, sleep: { fake.waits.append($0) },
                                       tried: { tries[$0] = $1.count }) { try await fake.read($0) }
        return (read.values, read.failed, tries)
    }

    @Test func fourAtATimeKeepTheOrderOfTheBatches() async {
        let fake = FakeCatalog()
        let read = await readAtOnce(10, fake)
        #expect(read.values == (0..<10).map { $0 * 10 })
        #expect(!read.failed)
        #expect(fake.most == 4)
        #expect(fake.asked.first == 0 && fake.asked.count == 10)
        #expect(read.tries == Dictionary(uniqueKeysWithValues: (0..<10).map { ($0, 1) }))
    }

    @Test func aRefusedRequestReadsAgainAndTheRestGoOneAtATime() async {
        let fake = FakeCatalog()
        fake.atMost = 2
        let read = await readAtOnce(10, fake)
        #expect(read.values == (0..<10).map { $0 * 10 })  // nothing lost, still in order
        #expect(!read.failed)
        #expect(fake.asked == [0, 1, 2, 3, 4, 3, 4, 5, 6, 7, 8, 9])  // one group, then alone
        #expect(read.tries[3] == 2 && read.tries[5] == 1)
    }

    @Test func aBatchThatFailsForGoodInAGroupIsSkippedAndTheRestTryOnce() async {
        let fake = FakeCatalog()
        fake.broken = [2, 7]
        let read = await readAtOnce(9, fake)
        #expect(read.values == [0, 10, 30, 40, 50, 60, 80])
        #expect(read.failed)
        #expect(fake.waits == [.seconds(1), .seconds(3)])  // batch 2 only
        #expect(read.tries[2] == 4 && read.tries[7] == 1)
    }

    @Test func anUnreachableCatalogIsNeverAskedFourAtATime() async {
        let fake = FakeCatalog()
        fake.broken = Set(0..<12)
        let read = await readAtOnce(12, fake)
        #expect(read.values.isEmpty && read.failed)
        #expect(fake.most == 1)
        #expect(fake.waits == [.seconds(1), .seconds(3)])
        #expect(fake.asked.count == 3 + 11)
    }
}
