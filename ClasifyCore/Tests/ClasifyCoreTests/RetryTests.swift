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

    @Test func theLibraryAsksForOneRereadAfter30s() {
        #expect(Retry.rereadAfter == .seconds(30))
    }

    @Test func aCoverWaits5sAfterTheFirstFailureAnd30sAfterTheSecond() {
        #expect(Retry.coverWait(failures: 0) == .zero)
        #expect(Retry.coverWait(failures: 1) == .seconds(5))
        #expect(Retry.coverWait(failures: 2) == .seconds(30))
        #expect(Retry.coverWait(failures: 7) == .seconds(30))
    }
}
