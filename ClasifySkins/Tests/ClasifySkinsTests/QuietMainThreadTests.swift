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

    /// Short gaps between two holds are not quiet: the 2 s start again after the last late look.
    /// After it was quiet, a late look starts the wait again.

    /// A main thread that is never quiet: the wait gives up at its limit and says so once; the
    /// waits after it are one look.

    /// The real main thread, held three times for 1 s with 0.3 s between: the wait ends only after
    /// the last hold and 2 s of quiet.

    private static func hold(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }
}
