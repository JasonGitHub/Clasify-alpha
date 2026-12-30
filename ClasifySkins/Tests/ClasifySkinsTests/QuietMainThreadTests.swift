import Foundation
import QuartzCore
import Testing

@testable import ClasifySkins

/// #1482: the wait before each motion window test (`QuietMainThread`). It holds the window turn
/// itself, so no motion test runs while these hold the main thread.
@MainActor @Suite(.serialized, .windowTurn) struct QuietMainThreadTests {
    /// A wait whose looks take `times`, then 1/60 s each.
    private func made(_ times: [Double]) -> QuietMainThread {
        var left = times
        return QuietMainThread { left.isEmpty ? 1.0 / 60 : left.removeFirst() }
    }

    /// A quiet main thread costs about 2 s once, then one look for each test.
    @Test func aQuietMainThreadCostsTwoSecondsOnce() async throws {
        let thread = made([])
        let first = try await thread.wait(), second = try await thread.wait()
        #expect(abs(first.seconds - QuietMainThread.calm) < 0.05 && !first.gaveUp, "\(first)")
        #expect(second.looks == 1 && !second.gaveUp, "\(second)")
    }

    /// Short gaps between two holds are not quiet: the 2 s start again after the last late look.
    /// After it was quiet, a late look starts the wait again.
    @Test func aLateLookStartsTheWaitAgain() async throws {
        let gap = [Double](repeating: 1.0 / 60, count: 100)  // 1.7 s
        let thread = made([880] + gap + [10] + gap + [0.5])
        let first = try await thread.wait()
        #expect(first.looks > 203 && abs(first.seconds - (880 + 10 + 0.5 + 200.0 / 60 + 2)) < 0.05 && !first.gaveUp, "\(first)")
        let calm = [Double](repeating: 0.25, count: 8)  // 2 s: quiet; then one look, then a late one
        let again = made(calm + [0.25, 3])
        for _ in 0..<2 { _ = try await again.wait() }
        let third = try await again.wait()
        #expect(third.looks > 100 && abs(third.seconds - 5) < 0.05, "\(third)")
    }

    /// A main thread that is never quiet: the wait gives up at its limit and says so once; the
    /// waits after it are one look.
    @Test func theWaitNeverHangsTheRun() async throws {
        let thread = QuietMainThread { 0.7 }
        let first = try await thread.wait(), second = try await thread.wait()
        #expect(first.gaveUp && first.looks == Int(QuietMainThread.limit / QuietMainThread.late), "\(first)")
        #expect(!second.gaveUp && second.looks == 1, "\(second)")
    }

    /// The real main thread, held three times for 1 s with 0.3 s between: the wait ends only after
    /// the last hold and 2 s of quiet.
    @Test func aHeldMainThreadDelaysTheStart() async throws {
        var ended = 0.0, holds = 0
        let holder = Task { @MainActor in
            for _ in 0..<3 {
                Self.hold(1)
                holds += 1
                ended = CACurrentMediaTime()
                try await Task.sleep(nanoseconds: 300_000_000)
            }
        }
        let wait = try await QuietMainThread().wait()
        let after = CACurrentMediaTime() - ended
        try await holder.value
        print("QuietMainThread: \(holds) holds of 1 s, the wait took \(String(format: "%.2f", wait.seconds)) s "
            + "and ended \(String(format: "%.2f", after)) s after the last hold")
        #expect(holds == 3 && !wait.gaveUp, "\(holds) holds, \(wait)")
        #expect(after >= QuietMainThread.calm - 0.1, "ended \(after) s after the last hold")
    }

    private static func hold(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }
}
