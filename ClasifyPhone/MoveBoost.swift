import ClasifyCore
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
    /// CLA-304 (log only): the running link's counts, and when it started.
    private var tick: Tick?
    private var startedAt = 0.0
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
            guard let link else { return }
            link.invalidate()
            self.link = nil
            // One line per link: the display's frame length while it ran. 8.3 ms = 120 Hz.
            if let tick {
                let ms = Int(((CACurrentMediaTime() - startedAt) * 1000).rounded())
                PlayLog.shared.add("boost: \(ms) ms, \(tick.count) ticks, frame \(Self.ms(tick.shortest))-\(Self.ms(tick.longest)) ms")
            }
            tick = nil
            return
        }
        if link == nil {
            let tick = Tick()
            let link = CADisplayLink(target: tick, selector: #selector(Tick.tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            self.link = link
            self.tick = tick
            startedAt = CACurrentMediaTime()
            PlayLog.shared.add("boost: asked 80-120 Hz")
        }
        let started = generation
        Task { @MainActor in
            try? await Task.sleep(for: Self.limit)
            if generation == started { set(false) }
        }
    }

    private static func ms(_ seconds: Double) -> String {
        seconds.isFinite ? String(format: "%.1f", seconds * 1000) : "-"
    }

    /// The link's target (the link keeps it). CLA-304 (log only): it counts the ticks and keeps
    /// the shortest and longest frame the display gave (`targetTimestamp - timestamp`).
    @MainActor final class Tick: NSObject {
        private(set) var count = 0
        private(set) var shortest = Double.infinity
        private(set) var longest = 0.0

        @objc func tick(_ link: CADisplayLink) {
            count += 1
            let frame = link.targetTimestamp - link.timestamp
            shortest = min(shortest, frame)
            longest = max(longest, frame)
        }
    }
}
