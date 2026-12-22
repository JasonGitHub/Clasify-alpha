/// CLA-398 (P1): a tester's Cover Flow showed its loading look with no end on Wi-Fi. No MusicKit
/// request has a time limit, and the library read is kept and shared, so a request that never
/// answers held every later open too. `TimeLimit.run` ends the wait at a limit; `KeptRead`
/// drops a kept read that failed (also at the limit), so the next read asks again.
/// Plain Swift, so the tests can run a read that never answers.
public enum TimeLimit {
    /// The limit passed before the work answered.
    public struct Hit: Error, Equatable, Sendable {
        public let limit: Duration
    }

    /// CLA-398: the limits, each far above the longest time seen in Jason's logs (see the PR).
    /// One catalog request (one batch of at most 100 keys): logs 3-1763 ms.
    public static let catalogRequest = Duration.seconds(15)
    /// One on-device library request (an album list batch, or one album's songs): logs read all
    /// 13-32 albums in 90-189 ms.
    public static let libraryRequest = Duration.seconds(20)
    /// The subscription check at sign-in.
    public static let subscriptionCheck = Duration.seconds(10)

    /// The real sleep. A cancelled wait ends at once.
    public static func sleep(_ wait: Duration) async { try? await Task.sleep(for: wait) }

    /// `work`'s answer, or `Hit` when `limit` passes first. The work is not stopped: it goes on
    /// by itself, and its late answer is dropped. (Not a task group: it would wait for a child
    /// that never ends, Codex on #761.)
    @MainActor
    public static func run<T: Sendable>(
        _ limit: Duration,
        sleep: @escaping @Sendable (Duration) async -> Void = TimeLimit.sleep,
        _ work: @escaping @MainActor () async throws -> T
    ) async throws -> T {
        try await work()  // RED STUB: no limit yet
    }

    /// Resumes `run`'s continuation once: the first of the answer and the limit.
    @MainActor private final class Once<T: Sendable> {
        private var done: CheckedContinuation<T, any Error>?
        init(_ done: CheckedContinuation<T, any Error>) { self.done = done }
        func finish(_ result: Result<T, any Error>) {
            done?.resume(with: result)
            done = nil
        }
    }
}

/// CLA-398: one read, shared while it runs and kept after it works. A read that fails (also at
/// a `TimeLimit`) is dropped, so the next `value` starts a new one.
@MainActor
public final class KeptRead<T: Sendable> {
    private var read: Task<T, any Error>?

    public init() {}

    /// A read runs or is kept.
    public var isKept: Bool { read != nil }

    /// The kept read's answer, or a new read made by `make`.
    public func value(_ make: @escaping @MainActor () async throws -> T) async throws -> T {
        let read = self.read ?? Task { try await make() }
        self.read = read
        do {
            return try await read.value
        } catch {
            throw error
        }
    }

    /// The next `value` reads again.
    public func forget() { read = nil }
}
