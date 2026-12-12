/// Waits between tries of a read that can fail for a short time, such as a network read
/// (CLA-202: Cover Flow covers that came only later). Plain Swift, so the tests can count the
/// tries and the waits with a fake sleep, and never touch the network.
public enum Retry {
    /// A catalog read tries again 2 times: after 1 s, then after 3 s.
    public static let catalogWaits: [Duration] = [.seconds(1), .seconds(3)]

    /// After a failed read the library asks for one reread of the shown lists after this wait.
    public static let rereadAfter = Duration.seconds(30)

    /// How long a cover that failed `failures` times waits before it loads again: 5 s after the
    /// first failure, 30 s after the second and later ones. No wait with no failure.
    public static func coverWait(failures: Int) -> Duration {
        switch failures {
        case ...0: .zero
        case 1: .seconds(5)
        default: .seconds(30)
        }
    }

    /// The real sleep. A cancelled wait ends at once.
    public static func sleep(_ wait: Duration) async { try? await Task.sleep(for: wait) }

    /// `read`'s value: it tries once, then once more after each of `waits`, until one try works.
    /// nil when every try throws, or when the task is cancelled before the next try.
    @MainActor
    public static func value<T>(
        waits: [Duration] = catalogWaits,
        sleep: @MainActor (Duration) async -> Void = Retry.sleep,
        _ read: @MainActor () async throws -> T
    ) async -> T? {
        if let value = try? await read() { return value }
        for wait in waits {
            await sleep(wait)
            if Task.isCancelled { return nil }
            if let value = try? await read() { return value }
        }
        return nil
    }

    /// `read` for each batch, in order, each with `value`'s tries. After the first batch that
    /// still fails, the later batches try once only, with no wait, so a catalog that can't be
    /// reached at all costs the waits once per call, not once per batch (CTO, #698). `failed`
    /// is true when any batch gave nothing.
    @MainActor
    public static func batches<Batch, T>(
        _ batches: [Batch],
        waits: [Duration] = catalogWaits,
        sleep: @MainActor (Duration) async -> Void = Retry.sleep,
        _ read: @MainActor (Batch) async throws -> T
    ) async -> (values: [T], failed: Bool) {
        var values: [T] = [], failed = false
        for batch in batches {
            if let value = await value(waits: failed ? [] : waits, sleep: sleep, { try await read(batch) }) {
                values.append(value)
            } else {
                failed = true
            }
        }
        return (values, failed)
    }
}
