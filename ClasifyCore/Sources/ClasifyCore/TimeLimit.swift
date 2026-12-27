/// CLA-398 (P1): a tester's Cover Flow showed its loading look with no end on Wi-Fi. No MusicKit
/// request has a time limit, and the library read is kept and shared, so a request that never
/// answers held every later open too. `TimeLimit.run` ends the wait at a limit; `KeptRead`
/// drops a kept read that failed (also at the limit), so the next read asks again.
/// Plain Swift, so the tests can run a read that never answers.
public enum TimeLimit {
    /// The limit passed before the work answered.
    public struct Hit: Error, Equatable, Sendable {
        public let limit: Duration
        public init(limit: Duration) { self.limit = limit }
    }

    /// CLA-398: the limits, each far above the longest time seen in Jason's logs (see the PR).
    /// One catalog request (one batch of at most 100 keys): logs 3-1763 ms.
    public static let catalogRequest = Duration.seconds(10)
    /// The on-device library's album list (all its batches): logs read all 13-32 albums and
    /// their songs in 90-189 ms.
    public static let albumList = Duration.seconds(60)
    /// #1423: the on-device library's playlist list (all its batches), the same as the album list
    /// (Jason 03:47 JST 12-27: "Can’t reach" after 60 seconds, as Albums).
    public static let playlistList = albumList
    /// #1423: one playlist or Favorite Songs, with its songs (all their batches), and the artist
    /// list (all its batches): the same (Jason 04:23 JST 12-27, "Yes, all of them").
    public static let playlistSongs = albumList
    public static let artistList = albumList
    /// One album's songs, on the device.
    public static let albumSongs = Duration.seconds(20)
    /// The subscription check at sign-in.
    public static let subscriptionCheck = Duration.seconds(10)

    /// The real sleep. A cancelled wait ends at once.
    public static func sleep(_ wait: Duration) async { try? await Task.sleep(for: wait) }

    /// `work`'s answer, or `Hit` when `limit` passes first. The work is not stopped: it goes on
    /// by itself, and its late answer is dropped. (Not a task group: it would wait for a child
    /// that never ends, Codex on #761.) All on the main actor, so the answer need not be
    /// Sendable (MusicKit's types are not, in the macOS 15 SDK).
    @MainActor
    public static func run<T>(
        _ limit: Duration,
        sleep: @escaping @Sendable (Duration) async -> Void = TimeLimit.sleep,
        _ work: @escaping @MainActor () async throws -> T
    ) async throws -> T {
        let answer = Answer<T>()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            let once = Once(done)
            Task { @MainActor in
                do { answer.result = .success(try await work()) } catch { answer.result = .failure(error) }
                once.finish()
            }
            Task { @MainActor in
                await sleep(limit)
                once.finish()
            }
        }
        guard let result = answer.result else { throw Hit(limit: limit) }
        return try result.get()
    }

    /// The work's answer, once it came.
    @MainActor private final class Answer<T> {
        var result: Result<T, any Error>?
    }

    /// Resumes `run`'s wait once: the first of the answer and the limit.
    @MainActor private final class Once {
        private var done: CheckedContinuation<Void, Never>?
        init(_ done: CheckedContinuation<Void, Never>) { self.done = done }
        func finish() {
            done?.resume()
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
    var isKept: Bool { read != nil }

    /// The kept read's answer, or a new read made by `make`.
    public func value(_ make: @escaping @MainActor () async throws -> T) async throws -> T {
        let read = self.read ?? Task { try await make() }
        self.read = read
        do {
            return try await read.value
        } catch {
            if self.read == read { self.read = nil }
            throw error
        }
    }

    /// The next `value` reads again.
    public func forget() { read = nil }
}
