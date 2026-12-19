import ClasifyCore
import CoreFoundation
import Foundation

/// Smooth moves PR 1 (log only; Jason's OK 18:19 JST 12-19): while `MainWork` is on (a screen
/// move, a move clock hold, a Cover Flow glide, the first run), three observers on the main run
/// loop open two `MainWork` spans, so the work that no named span holds is named too:
/// - "main tasks": a run loop pass, from the wake (`afterWaiting`) to the wait (`beforeWaiting`).
///   Its own time (less the spans in it) is the task jobs and main queue blocks: the read code
///   between its awaits, timers, sources.
/// - "draw": the `beforeWaiting` observers, from the first (order `Int.min`) to the last
///   (order `Int.max`): SwiftUI's update and layout and Core Animation's commit run there.
/// A run loop pass with no wait (a busy loop) stays in one "main tasks" span. Off, the
/// observers are removed: they cost nothing outside these times.
@MainActor
final class PhoneRunLoopWork {
    static let shared = PhoneRunLoopWork()

    private var observers: [CFRunLoopObserver] = []
    private var pass: Int?
    private var draw: Int?

    func set(on: Bool) {
        on ? add() : remove()
    }

    private func add() {
        guard observers.isEmpty else { return }
        let wake = Self.observer(.afterWaiting, order: Int.min) {
            let work = PhoneRunLoopWork.shared
            MainWork.shared.end(work.pass)  // a pass with no wait seen: ends here
            work.pass = MainWork.shared.begin("main tasks")
        }
        let drawStart = Self.observer([.beforeWaiting, .exit], order: Int.min) {
            PhoneRunLoopWork.shared.draw = MainWork.shared.begin("draw")
        }
        let drawEnd = Self.observer([.beforeWaiting, .exit], order: Int.max) {
            let work = PhoneRunLoopWork.shared
            MainWork.shared.end(work.draw)
            MainWork.shared.end(work.pass)
            (work.draw, work.pass) = (nil, nil)
        }
        observers = [wake, drawStart, drawEnd]
        for o in observers { CFRunLoopAddObserver(CFRunLoopGetMain(), o, .commonModes) }
    }

    private func remove() {
        for o in observers {
            CFRunLoopRemoveObserver(CFRunLoopGetMain(), o, .commonModes)
            CFRunLoopObserverInvalidate(o)
        }
        observers = []
        MainWork.shared.end(draw)
        MainWork.shared.end(pass)
        (draw, pass) = (nil, nil)
    }

    private nonisolated static func observer(_ activities: CFRunLoopActivity, order: Int,
                                             _ step: @escaping @MainActor @Sendable () -> Void) -> CFRunLoopObserver {
        CFRunLoopObserverCreateWithHandler(nil, activities.rawValue, true, order) { _, _ in
            // The main run loop's observers run on the main thread.
            MainActor.assumeIsolated { step() }
        }
    }
}
