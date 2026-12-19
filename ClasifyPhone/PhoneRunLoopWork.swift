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
/// - "main idle" (gap fields, CTO 12-20): from the last `beforeWaiting` observer to the wake: the
///   main thread sleeps, waiting for a display tick or an event. A gap's note then says "main
///   idle", not "other" (build 150: "late gaps 367 ms (... other 179.3 ms)").
/// A run loop pass with no wait (a busy loop) stays in one "main tasks" span. Off, the
/// observers are removed: they cost nothing outside these times.
@MainActor
final class PhoneRunLoopWork {
    static let shared = PhoneRunLoopWork()

    private var observers: [CFRunLoopObserver] = []
    private var pass: Int?
    private var draw: Int?
    private var idle: Int?

    func set(on: Bool) {
        on ? add() : remove()
    }

    private func add() {
        guard observers.isEmpty else { return }
        let wake = Self.observer(.afterWaiting, order: Int.min) { _ in
            let work = PhoneRunLoopWork.shared
            MainWork.shared.end(work.idle)  // gap fields: the sleep ends at the wake
            work.idle = nil
            MainWork.shared.end(work.pass)  // a pass with no wait seen: ends here
            work.pass = MainWork.shared.begin("main tasks")
        }
        let drawStart = Self.observer([.beforeWaiting, .exit], order: Int.min) { _ in
            PhoneRunLoopWork.shared.draw = MainWork.shared.begin("draw")
        }
        let drawEnd = Self.observer([.beforeWaiting, .exit], order: Int.max) { waits in
            let work = PhoneRunLoopWork.shared
            MainWork.shared.end(work.draw)
            MainWork.shared.end(work.pass)
            (work.draw, work.pass) = (nil, nil)
            // Gap fields: before a wait (not at a mode's `.exit`, where the outer loop may go on
            // working), the main thread sleeps until the wake.
            MainWork.shared.end(work.idle)
            work.idle = waits ? MainWork.shared.begin("main idle") : nil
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
        MainWork.shared.end(idle)
        MainWork.shared.end(draw)
        MainWork.shared.end(pass)
        (draw, pass, idle) = (nil, nil, nil)
    }

    /// `step` gets true before a wait (`beforeWaiting`), false for the other activities.
    private nonisolated static func observer(_ activities: CFRunLoopActivity, order: Int,
                                             _ step: @escaping @MainActor @Sendable (Bool) -> Void) -> CFRunLoopObserver {
        CFRunLoopObserverCreateWithHandler(nil, activities.rawValue, true, order) { _, activity in
            let waits = activity == .beforeWaiting
            // The main run loop's observers run on the main thread.
            MainActor.assumeIsolated { step(waits) }
        }
    }
}
