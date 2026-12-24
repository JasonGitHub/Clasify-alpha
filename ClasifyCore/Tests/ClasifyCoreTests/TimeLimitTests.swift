import Testing
@testable import ClasifyCore

/// CLA-398 (P1): a MusicKit read that never answers held Cover Flow's loading look with no end.
@MainActor
struct TimeLimitTests {
    /// A read that does not answer before the limit (2 s, far past each limit here; a test never
    /// waits for it, so it stands for a read that never answers).
    static func never() async throws -> Int {
        try await Task.sleep(for: .seconds(2))
        return -1
    }
    static let atOnce: @Sendable (Duration) async -> Void = { _ in }
    static let long: @Sendable (Duration) async -> Void = { _ in try? await Task.sleep(for: .seconds(3600)) }

    @Test func aReadThatAnswersGivesItsAnswer() async throws {
        let value = try await TimeLimit.run(.seconds(5), sleep: Self.long) { 7 }
        #expect(value == 7)
    }

    @Test func aReadThatNeverAnswersEndsAtTheLimit() async {
        await #expect(throws: TimeLimit.Hit(limit: .seconds(5))) {
            try await TimeLimit.run(.seconds(5), sleep: Self.atOnce) { try await Self.never() }
        }
    }

    @Test func aReadThatFailsGivesItsError() async {
        struct Failed: Error, Equatable {}
        await #expect(throws: Failed()) {
            try await TimeLimit.run(.seconds(5), sleep: Self.long) { () async throws -> Int in throw Failed() }
        }
    }

    /// The limit is real time with the real sleep: a short limit ends a read that never answers.
    /// The read waits an hour here: with many tests on the main actor, a 2 s read could come
    /// back before the limit's wake (macOS CI on a8bec3a).
    @Test func theRealSleepEndsAtTheLimit() async {
        await #expect(throws: TimeLimit.Hit.self) {
            try await TimeLimit.run(.milliseconds(20)) { () async throws -> Int in
                try await Task.sleep(for: .seconds(3600))
                return -1
            }
        }
    }

    @Test func aKeptReadThatHitsTheLimitIsDroppedAndTheNextReadAsksAgain() async throws {
        let kept = KeptRead<Int>()
        var asked = 0
        await #expect(throws: TimeLimit.Hit.self) {
            try await kept.value {
                asked += 1
                return try await TimeLimit.run(.seconds(20), sleep: Self.atOnce) { try await Self.never() }
            }
        }
        #expect(asked == 1 && !kept.isKept)
        let value = try await kept.value { asked += 1; return 3 }
        #expect(value == 3 && asked == 2)
    }

    @Test func aKeptReadThatWorkedIsKeptAndShared() async throws {
        let kept = KeptRead<Int>()
        var asked = 0
        #expect(try await kept.value { asked += 1; return 4 } == 4)
        #expect(try await kept.value { asked += 1; return 5 } == 4)  // the kept answer
        #expect(asked == 1 && kept.isKept)
        kept.forget()
        #expect(try await kept.value { asked += 1; return 6 } == 6)
        #expect(asked == 2)
    }

    @Test func theLimitsAreFarAboveTheLogsLongestTimes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLimitsAreFarAboveTheLogsLongestTimes") }

        #expect(TimeLimit.catalogRequest >= .milliseconds(1763) * 5)
        #expect(TimeLimit.albumSongs >= .seconds(10) && TimeLimit.albumList >= .seconds(30))
        #expect(TimeLimit.subscriptionCheck >= .seconds(5))
    }
}
