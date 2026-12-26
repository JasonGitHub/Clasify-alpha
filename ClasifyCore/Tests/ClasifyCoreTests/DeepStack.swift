#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif
import Foundation
@testable import ClasifyCore

/// #1194: the reducer in tests runs on a thread of its own with an 8 MB stack, like the app's
/// prepared path (`Store.preparedStack`, CLA-392). A Swift Testing thread has only 512 KB on
/// macOS, and a debug `reduce` reaches about 366 KB (CLA-350): a test frame that holds several
/// `AppState` values (2.8 KB each) under it could pass the limit (signal 10). The stack guards
/// (`ReducerStackTests`, `InnerStackTests`) keep their own 1 MB thread and the 400 KB limit, so
/// a deeper reducer still fails CI. `#expect` stays in the test, so a failure names its line.
let deepStack = 8 << 20

/// `reduce` on the 8 MB thread, for each action in order. Gives the effects of all of them.
@discardableResult
func reduceDeep(_ s: inout AppState, _ actions: [Action], _ env: Dependencies) -> [Effect] {
    let run = DeepRun(state: s, actions: actions, env: env)
    DeepRun.start(run)
    s = run.state
    return run.effects
}

/// `reduce` on the 8 MB thread, for one action.
@discardableResult
func reduceDeep(_ s: inout AppState, _ action: Action, _ env: Dependencies) -> [Effect] {
    reduceDeep(&s, [action], env)
}

/// One run: the state goes in, the state and effects come out.
///
/// Not `Sendable`, and safe without it: the test thread makes it, hands it to the new thread as
/// a raw pointer, and does not touch it until `pthread_join` returns. Only one thread uses it at
/// any time, and the join orders the writes before the reads.
///
/// A new `@TaskLocal` that the reducer reads must be added here too (CTO rule, 12-23): read it
/// in the stored properties below and set it again in `run`, or tests that set it see its default.
final class DeepRun {
    var state: AppState
    let actions: [Action]
    let env: Dependencies
    var effects: [Effect] = []
    /// The test's task locals, read on the test thread: a new thread has none of its own, so
    /// `run` sets them again there (as `Store`'s prepared path does for `firstRunFadeOn`).
    let fade = AppState.firstRunFadeOn
    #if DEBUG
    let folds = Album.SortKey.folds
    #endif

    init(state: AppState, actions: [Action], env: Dependencies) {
        self.state = state; self.actions = actions; self.env = env
    }

    func run() {
        AppState.$firstRunFadeOn.withValue(fade) {
            #if DEBUG
            Album.SortKey.$folds.withValue(folds) { reduceAll() }
            #else
            reduceAll()
            #endif
        }
    }

    private func reduceAll() {
        for action in actions { effects += reduce(&state, action, env) }
    }

    /// The mark of a thread that runs the reducer in place: the stack guards' own thread
    /// (`ReducerStackTests.highWater`), so they still measure the reducer itself.
    static let inPlace = "clasify.deepStack.inPlace"

    /// Marks the current thread: `reduceDeep` runs in place on it.
    static func markInPlace() { Thread.current.threadDictionary[inPlace] = true }

    /// Runs `run` on a new thread with `deepStack` bytes of stack and waits for it; in place on
    /// a marked thread, or if the thread cannot start, as before #1194.
    static func start(_ run: DeepRun) {
        if Thread.current.threadDictionary[inPlace] != nil { return run.run() }
        var attr = pthread_attr_t()
        pthread_attr_init(&attr)
        defer { pthread_attr_destroy(&attr) }
        let arg = Unmanaged.passRetained(run).toOpaque()
        guard pthread_attr_setstacksize(&attr, deepStack) == 0 else {
            Unmanaged<DeepRun>.fromOpaque(arg).release()
            return run.run()
        }
        #if canImport(Darwin)
        var thread: pthread_t?
        guard pthread_create(&thread, &attr, { DeepRun.main($0) }, arg) == 0, let thread else {
            Unmanaged<DeepRun>.fromOpaque(arg).release()
            return run.run()
        }
        pthread_join(thread, nil)
        #else
        var thread = pthread_t()
        guard pthread_create(&thread, &attr, { DeepRun.main($0) }, arg) == 0 else {
            Unmanaged<DeepRun>.fromOpaque(arg).release()
            return run.run()
        }
        pthread_join(thread, nil)
        #endif
    }

    static func main(_ arg: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
        guard let arg else { return nil }
        Unmanaged<DeepRun>.fromOpaque(arg).takeRetainedValue().run()
        return nil
    }
}
