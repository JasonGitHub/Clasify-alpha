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
    /// CLA-314: `tried` gets each try's time and error (nil when it worked), in order.
    @MainActor
    public static func value<T>(
        waits: [Duration] = catalogWaits,
        sleep: @MainActor (Duration) async -> Void = Retry.sleep,
        tried: @MainActor (Try) -> Void = { _ in },
        _ read: @MainActor () async throws -> T
    ) async -> T? {
        func once() async -> T? {
            let started = ContinuousClock.now
            do {
                let value = try await read()
                tried(Try(ms: PlayLog.ms(since: started), error: nil))
                return value
            } catch {
                tried(Try(ms: PlayLog.ms(since: started), error: error))
                return nil
            }
        }
        if let value = await once() { return value }
        for wait in waits {
            await sleep(wait)
            if Task.isCancelled { return nil }
            if let value = await once() { return value }
        }
        return nil
    }

    /// CLA-314: one try of a read: how long it took, and its error, nil when it worked.
    public struct Try: Sendable {
        public let ms: Int
        public let error: (any Error)?
        public init(ms: Int, error: (any Error)?) {
            self.ms = ms
            self.error = error
        }
    }

    /// CLA-314: the play log line for batch `index` (from 0) of `count`, or nil when it needed one
    /// try of at most 1 s. Times and error kinds only (`kind` gives an error's domain and code),
    /// never an ID or a name.
    public static func batchLine(index: Int, count: Int, tries: [Try], kind: (any Error) -> String) -> String? {
        guard tries.count > 1 || tries.contains(where: { $0.ms > 1000 }) else { return nil }
        let times = tries.map { String($0.ms) }.joined(separator: "/")
        let errors = tries.compactMap { $0.error.map(kind) }
        return "catalog batch \(index + 1) of \(count): tries \(tries.count), ms per try \(times)"
            + (errors.isEmpty ? ", no error" : ", errors " + errors.joined(separator: "; "))
    }

    /// `read` for each batch, in order, each with `value`'s tries. After the first batch that
    /// still fails, the later batches try once only, with no wait, so a catalog that can't be
    /// reached at all costs the waits once per call, not once per batch (CTO, #698). `failed`
    /// is true when any batch gave nothing. CLA-314: `tried` gets each batch's tries when it ends.
    @MainActor
    public static func batches<Batch, T>(
        _ batches: [Batch],
        waits: [Duration] = catalogWaits,
        sleep: @MainActor (Duration) async -> Void = Retry.sleep,
        tried: @MainActor (_ index: Int, _ tries: [Try]) -> Void = { _, _ in },
        _ read: @MainActor (Batch) async throws -> T
    ) async -> (values: [T], failed: Bool) {
        var values: [T] = [], failed = false
        for (index, batch) in batches.enumerated() {
            var tries: [Try] = []
            let value = await value(waits: failed ? [] : waits, sleep: sleep, tried: { tries.append($0) }) { try await read(batch) }
            tried(index, tries)
            if let value {
                values.append(value)
            } else {
                failed = true
            }
        }
        return (values, failed)
    }

    /// #1425: `batches` for a long read, at most `atOnce` at a time, the values still in batch
    /// order. The first batch reads alone, so a catalog that can't be reached costs the waits
    /// once. When a batch fails in a group (Apple refuses so many at a time, or the network went),
    /// the failed ones and all later ones read one at a time, each with `batches`' tries.
    @MainActor
    public static func batches<Batch: Sendable, T: Sendable>(
        _ batches: [Batch],
        atOnce: Int,
        waits: [Duration] = catalogWaits,
        sleep: @MainActor (Duration) async -> Void = Retry.sleep,
        tried: @MainActor (_ index: Int, _ tries: [Try]) -> Void = { _, _ in },
        _ read: @escaping @MainActor (Batch) async throws -> T
    ) async -> (values: [T], failed: Bool) {
        var values = [T?](repeating: nil, count: batches.count), tries = [[Try]](repeating: [], count: batches.count)
        var failed = false
        func alone(_ i: Int) async {
            values[i] = await value(waits: failed ? [] : waits, sleep: sleep, tried: { tries[i].append($0) }) { try await read(batches[i]) }
            tried(i, tries[i])
            if values[i] == nil { failed = true }
        }
        var next = 0, together = false
        while next < batches.count {
            guard together, atOnce > 1, batches.count - next > 1 else {
                await alone(next)
                together = next == 0 && !failed
                next += 1
                continue
            }
            let group = next..<min(next + atOnce, batches.count)
            next = group.upperBound
            await withTaskGroup(of: (Int, T?, [Try]).self) { tasks in
                for i in group {
                    let batch = batches[i]
                    tasks.addTask { @Sendable @MainActor in
                        var mine: [Try] = []
                        let value = await value(waits: [], tried: { mine.append($0) }) { try await read(batch) }
                        return (i, value, mine)
                    }
                }
                for await (i, value, mine) in tasks { (values[i], tries[i]) = (value, mine) }
            }
            for i in group {
                if values[i] == nil {
                    together = false
                    await alone(i)
                } else {
                    tried(i, tries[i])
                }
            }
        }
        return (values.compactMap { $0 }, failed)
    }
}
