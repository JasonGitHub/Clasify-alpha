import Foundation

/// One shared run of a repeated job (CLA-377, plan builder4/reread-join/plan.md): callers that
/// ask while a run is going join it and get its answer, so two asks start one run, not one each.
/// Like the library reread's `libraryReread` + `libraryRereadID`, in one type with tests.
/// - `changed()`: the data changed, so the next ask starts a new run. The running one still ends
///   for those that wait on it.
/// - `reset()`: a log out, the same for the run.
/// - A run that ends after `changed()` or `reset()` does not clear a newer run.
@MainActor
public final class SharedRun<Value: Sendable> {
    private var running: Task<Value?, Never>?
    private var runID = 0
    /// How many runs started (tests).
    private(set) var startedCount = 0
    /// How many asks joined a running run (tests).
    private(set) var joinedCount = 0

    public init() {}

    /// Joins the running run, or starts `work`. `joined` is called when the ask joins (log).
    public func run(
        _ work: @escaping @MainActor @Sendable () async -> Value?,
        joined: () -> Void = {}
    ) async -> Value? {
        if let running {
            joinedCount += 1
            joined()
            return await running.value
        }
        runID += 1
        startedCount += 1
        let mine = runID
        let task = Task { @MainActor () -> Value? in
            let value = await work()
            if self.runID == mine { self.running = nil }
            return value
        }
        running = task
        return await task.value
    }

    /// The data changed: the next ask starts a new run.
    public func changed() {
        runID += 1
        running = nil
    }

    /// A log out: the next ask starts a new run.
    public func reset() { changed() }
}
