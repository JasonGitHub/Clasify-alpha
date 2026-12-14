import QuartzCore
import UIKit

/// CLA-304 120 Hz try (Jason "Ok" 20:54 JST 12-14): the log showed the screen moves at 56-60 fps
/// on a 120 Hz phone. While a move runs (0.2 to 0.45 s), a display link asks the display for up
/// to 120 Hz; Core Animation runs the screen at the highest rate anyone asks for. The link does
/// no work in its callback. It stops when the move ends, when the app goes to the background,
/// and after 1 s at most, so it is never left running. Not tested on a real 120 Hz screen here:
/// the move log line shows the result.
@MainActor final class MoveBoost {
    static let shared = MoveBoost()

    private var link: CADisplayLink?
    private var generation = 0
    /// The longest a link may run, in case a move's end never comes.
    static let limit: Duration = .seconds(1)

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { MoveBoost.shared.set(false) }
        }
    }

    /// The `moveRuns` hook: true when a move starts, false when it ends.
    func set(_ running: Bool) {
        generation += 1
        guard running else {
            link?.invalidate()
            link = nil
            return
        }
        if link == nil {
            let link = CADisplayLink(target: Tick(), selector: #selector(Tick.tick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        let started = generation
        Task { @MainActor in
            try? await Task.sleep(for: Self.limit)
            if generation == started { set(false) }
        }
    }

    /// The link's target (the link keeps it): it does nothing.
    final class Tick: NSObject {
        @objc func tick() {}
    }
}
