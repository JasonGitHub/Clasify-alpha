import AVFoundation
import ClasifyCore
import Foundation
import Synchronization
import Testing

@testable import ClasifySkins

/// #1492: the iPhone's wheel clicks. The engine that the phone uses renders here to memory, with no
/// sound output, so the samples show where each click starts.
@Suite struct EvenClickerTests {
    /// 20 steps, 50 ms apart, through buffers of 1,024 samples (the phone speaker's old grid):
    /// each click starts 2,205 samples after the last one, with the samples of today's click.

    /// The first click after the engine's start, asked for before the first buffer, sounds whole.

    /// The Mac's click stays bit for bit: the samples are those of the bundled WAV. At 48 kHz it is
    /// the same click: as long, and as loud.

    /// An output that the test holds in its start.
    final class FakeOutput: ClickOutput {
        struct Calls { var starts = 0, stops = 0, played: [Double] = [], runs = true, full = false, buffer: Double? = 0.010 }
        let calls = Mutex(Calls())
        let gate = DispatchSemaphore(value: 0)
        func start() -> Double? {
            gate.wait()
            return calls.withLock { $0.starts += 1; $0.runs = $0.buffer != nil; return $0.buffer }
        }
        func play(at start: Double) -> ClickResult {
            calls.withLock { c in
                guard c.runs else { return .notRunning }
                if !c.full { c.played.append(start) }
                return c.full ? .full : .taken
            }
        }
        func takeLate() -> Int { 0 }
        func stop() { calls.withLock { $0.stops += 1 } }
    }

    final class Phone: Sendable {
        let output = FakeOutput()
        let old = Mutex(0), time = Mutex(100.0), lines = Mutex<[String]>([])
        func clicker() -> EvenClicker {
            EvenClicker(output: output, old: { self.old.withLock { $0 += 1 } }, now: { self.time.withLock { $0 } },
                        log: { line in self.lines.withLock { $0.append(line) } })
        }
        var oldClicks: Int { old.withLock { $0 } }
        var played: [Double] { output.calls.withLock { $0.played } }
        var starts: Int { output.calls.withLock { $0.starts } }
    }

    /// Waits until `done`, 5 s at most.
    static func until(_ done: () -> Bool) async throws {
        for _ in 0..<1000 {
            if done() { return }  // asked once more it could step again
            try await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("not done in 5 s")
    }

    /// The first step after touch-down comes while the engine still starts: today's click, at once,
    /// with its tap. Then every step has the one delay.

    /// CLA-414: a step that reached the store late clicks at its own time; its tap waits as much less.

    /// A call stops the engine: the step still clicks, today's way, and the engine starts again.

    /// Too many clicks wait: this step makes today's click. The engine runs on, so the waiting clicks
    /// stay, and the next step goes through it.

    /// An engine that cannot start: every step makes today's click.

    /// Clicker off: no click, no engine, and the tap comes at once.
}
