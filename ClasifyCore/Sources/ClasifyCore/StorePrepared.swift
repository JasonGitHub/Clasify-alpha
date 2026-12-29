import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// Way A, PR 4 (plan builder2/reads-off-main/pr4-plan.md): a library read's result lands off the
/// main thread. The same `reduce` runs on a copy of the state on a thread of its own (CLA-392: with
/// an 8 MB stack), and the copy builds its album lists there. Back on the main actor, the store takes the copy only when no
/// write of the state came since the copy was taken; else it sends the result as before.
struct Prepared: Sendable {
    let state: AppState
    let effects: [Effect]
    /// Tests: whether the reduce ran on the main thread.
    let onMain: Bool
    /// Tests (CLA-392): the stack size in bytes of the thread the reduce ran on.
    let stack: Int

    static func onMainThread() -> Bool { Thread.isMainThread }

    /// The stack size in bytes of the current thread (CLA-392). On Linux, Foundation's number:
    /// the size set on a `Thread` it started, else its default (Glibc does not export
    /// `pthread_getattr_np` to Swift).
    static func threadStack() -> Int {
        #if canImport(Darwin)
        return pthread_get_stacksize_np(pthread_self())
        #else
        return Thread.current.stackSize
        #endif
    }
}

extension Store {
    /// The case names of this many last writes are kept, for the log line of a copy not used.
    static let writesKept = 16

    /// A write of the state (`sendNow`, the library writer): `name` is its case name (log only).
    func wrote(_ name: String) {
        writes &+= 1
        lastWrites[writes % Self.writesKept] = name
    }

    /// CLA-393: takes back the last `wrote`, for a send that changed nothing.
    func unwrote() {
        lastWrites[writes % Self.writesKept] = ""
        writes &-= 1
    }

    /// CLA-393: a `.readProgress` that gave no effect and left the state as it was. Off the first
    /// read's screen its reduce returns at its guard. The whole state is compared, not only the 5
    /// counts it writes, as `reduce`'s steps after the action run for every action; the arrays
    /// and tables it did not touch share their storage, so the compare stops at their identity.
    nonisolated static func changedNothing(_ action: Action, from before: AppState, to after: AppState, effects: [Effect]) -> Bool {
        guard case .readProgress = action, effects.isEmpty else { return false }
        return before == after
    }

    /// The case name of the first write after write number `mark`, or "" when not kept.
    func firstWrite(after mark: Int) -> String {
        writes - mark <= Self.writesKept ? lastWrites[(mark + 1) % Self.writesKept] : ""
    }

    /// Sends `action` (a read result) prepared off the main thread. `valid` is asked after each
    /// copy is made: false drops the result, as the caller's own guard did before it. PR 5: a
    /// write meanwhile makes a new copy of the live state, at most `retries` more times, then
    /// the plain send. Results land in the order their sends started: each waits for the one
    /// before it to land or drop before it makes its copy. All of it runs at user-initiated
    /// priority: a quiet read is a utility task, and on a busy machine (the #1490 walk) its result
    /// held the line for 15 s, with the songs of an open album behind it.
    func sendPrepared(_ action: Action, valid: @escaping @MainActor () -> Bool = { true }) async {
        let before = lastLanding
        let landing = Task(priority: .userInitiated) {
            await before?.value
            await prepareAndLand(action, valid: valid)
        }
        lastLanding = landing
        await landing.value
    }

    private func prepareAndLand(_ action: Action, valid: @MainActor () -> Bool) async {
        let start = ContinuousClock.now
        var attempt = 0
        while true {
            attempt += 1
            let (prepared, mark) = await prepare(action)
            afterPrepare?(action, attempt)
            guard valid() else { return }
            if writes == mark || attempt > Self.retries {
                return land(action, prepared, since: mark, start: start, attempt: attempt)
            }
        }
    }

    /// #1425: the covers of a first read (`ListFirst.land`), prepared as the reads are, in their
    /// order. The start is only a time.
    public func land(_ landing: CoverLanding) {
        guard landing.step != .started else { return send(.coversFound(landing)) }
        let gen = serviceGen
        Task { [weak self] in
            await self?.sendPrepared(.coversFound(landing)) { [weak self] in self?.serviceGen == gen }
        }
    }

    /// PR 5: new copies after the first one, when a write came meanwhile.
    static let retries = 2

    /// The copy: the state now, reduced by `action` off the main thread, with its lists built;
    /// and the write number it was taken at.
    func prepare(_ action: Action) async -> (Prepared, Int) {
        let snapshot = state, mark = writes
        var copied = self.env
        let moves = copied.artMoves()  // read on the main actor, where the app's closure must run
        copied.artMoves = { moves }
        let env2 = copied
        let fade = AppState.firstRunFadeOn  // a test's override: the own thread does not inherit it
        let prepared = await Self.onOwnStack {
            AppState.$firstRunFadeOn.withValue(fade) {
                var copy = snapshot
                let effects = reduce(&copy, action, env2)
                copy.warmLists()
                return Prepared(state: copy, effects: effects, onMain: Prepared.onMainThread(),
                                stack: Prepared.threadStack())
            }
        }
        return (prepared, mark)
    }

    /// CLA-392: the stack of the thread a prepared reduce runs on, the main thread's size. The
    /// Debug reduce passed the 512 KB of a cooperative thread (simulator walk crash, tracksRefreshed
    /// with Albums open); on the main thread it never did.
    nonisolated static let preparedStack = 8 << 20

    /// CLA-392: runs `work` on a thread of its own with `preparedStack` bytes of stack, and gives
    /// back its result. The thread always resumes the continuation once, so a cancel of the waiting
    /// task leaks nothing; like the detached task before it, `work` runs to its end.
    nonisolated static func onOwnStack<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { (done: CheckedContinuation<T, Never>) in
            let thread = Thread { done.resume(returning: work()) }
            thread.stackSize = preparedStack
            thread.qualityOfService = .userInitiated
            thread.start()
        }
    }

    /// Sends `action` with the copy when no write came since `mark`, else as before.
    func land(_ action: Action, _ prepared: Prepared, since mark: Int, start: ContinuousClock.Instant = .now, attempt: Int = 1) {
        let used = writes == mark
        if playLog.isOn {  // fixed words, the case names and ms only
            let ms = ReadSteps.text(ReadSteps.ms(ContinuousClock.now - start))
            let how = used ? "used on try \(attempt)" : "sent again after \(attempt) tries, \(writes - mark) writes meanwhile, first \(firstWrite(after: mark))"
            playLog.add("read prepared: \(Self.caseName(action)) \(ms) ms off main, \(how)")
        }
        send(action, prepared: used ? prepared : nil)
    }
}

extension AppState {
    /// Way A, PR 4: builds the album lists that the screens ask for after a read lands (the
    /// 143 and 145 logs: albums, cover flow, library joins, art pool, artist rows), so they are in
    /// the cache before the first frame. Each is a memo of `albumLists`; a list input's setter puts
    /// in a new cache, so a memo built here is the one the live state would build.
    func warmLists() {
        _ = albums
        _ = coverFlowAlbums
        _ = coverFlowIndex
        _ = libraryJoins
        _ = artPool
        _ = artistRows
    }
}
