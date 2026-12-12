/// CLA-202: runs only the newest of a fast run of asks, once the asks rest for `wait` seconds.
/// Apple Music's seek blocks the main actor for a moment, and a scrub asks for one on each
/// wheel step: on the iPhone a fast turn hung the app (Jason 19:40 JST 12-12). The bar
/// follows the wheel at once; the player jumps once, to the newest place.
@MainActor
public final class NewestWins<Value: Sendable> {
    /// The newest ask that has not run yet.
    public private(set) var value: Value?
    private var task: Task<Void, Never>?
    private let wait: Double
    private let sleep: @Sendable (Double) async -> Void
    private let run: (Value) -> Void

    /// `sleep` waits the given seconds; tests give a fake one.
    public init(
        wait: Double, sleep: @escaping @Sendable (Double) async -> Void = { seconds in _ = try? await Task.sleep(for: .seconds(seconds)) },
        run: @escaping (Value) -> Void
    ) {
        self.wait = wait
        self.sleep = sleep
        self.run = run
    }

    /// Keeps `value` in place of any older ask, and starts the wait again.
    public func ask(_ value: Value) {
        self.value = value
        task?.cancel()
        let wait = wait, sleep = sleep
        task = Task { [weak self] in
            await sleep(wait)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// Runs the newest ask now, if there is one (a play or pause right after a turn).
    public func flush() {
        task?.cancel()
        task = nil
        guard let value else { return }
        self.value = nil
        run(value)
    }

    /// Drops the ask (a new song, a skip or a stop).
    public func cancel() {
        task?.cancel()
        task = nil
        value = nil
    }
}
