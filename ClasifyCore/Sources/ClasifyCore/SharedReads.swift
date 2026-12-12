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

    /// Forgets the read of `key`. A read that runs still ends for those that wait for it.
    public func forget(_ key: Key) { reads[key] = nil }

    /// Forgets every read.
    public func forgetAll() { reads = [:] }
}
