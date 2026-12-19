/// Reads that many callers share, by key (CLA-223). The first ask for a key starts the read;
/// the others wait for that same read. A read that ends well is kept until `forget(_:)` or
/// `forgetAll()`, so a later ask reads nothing. A failed read leaves and throws its error, so the
/// next ask reads again. Memory only.
@MainActor
public final class SharedReads<Key: Hashable, Value: Sendable> {
    private var reads: [Key: Task<Value, any Error>] = [:]

    public nonisolated init() {}

    /// The kept or running read of `key`, or else a new read with `read`.
    public func value(_ key: Key, read: @escaping @MainActor () async throws -> Value) async throws -> Value {
        let task = reads[key] ?? Task { try await read() }
        reads[key] = task
        do {
            return try await task.value
        } catch {
            if reads[key] == task { reads[key] = nil }
            throw error
        }
    }

    /// The values of the kept reads, after any running read ends. Failed reads give nothing.
    public func values() async -> [Value] {
        var values: [Value] = []
        for task in reads.values { if let value = try? await task.value { values.append(value) } }
        return values
    }

    /// The kept or running read of `key`, if any, with no new read (repeat work, log only).
    public func kept(_ key: Key) -> Task<Value, any Error>? { reads[key] }

    /// Forgets the read of `key`. A read that runs still ends for those that wait for it.
    public func forget(_ key: Key) { reads[key] = nil }

    /// Forgets every read.
    public func forgetAll() { reads = [:] }
}
