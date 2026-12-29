import Foundation

/// #1492: when a wheel step's click starts on the iPhone. A click that starts as soon as it can waits
/// for the next sound buffer (23 ms on the speaker), so an even turn sounded uneven. Now each click
/// starts one fixed delay after its own step, at an exact sample. Times are seconds on one clock.
public enum ClickTiming {
    /// The delay with a buffer of about 10 ms, which the app asks iOS for (`bufferHint`).
    public static let delay = 0.030
    public static let bufferHint = 0.010

    /// The one delay of every click while the engine runs: iOS can prepare about two buffers ahead,
    /// and 5 ms more are for the step to reach the engine. 30 ms up to a buffer of 12.5 ms.
    public static func delay(buffer: Double) -> Double { max(delay, 2 * buffer + 0.005) }

    /// The sample at which a click for `start` begins, from one known pair of time and sample.
    public static func sample(at start: Double, knownTime: Double, knownSample: Int64, rate: Double) -> Int64 {
        knownSample + Int64(((start - knownTime) * rate).rounded())
    }

    /// Whether `sample` is in the buffer rendered last or before it: that click cannot start on time.
    public static func late(sample: Int64, lastRender: Int64, buffer: Double, rate: Double) -> Bool {
        sample < lastRender + Int64((buffer * rate).rounded(.up))
    }
}

/// #1492 (log only): the clicks of one wheel touch, for one play log line. No names, no IDs.
public struct ClickTouch: Equatable, Sendable {
    public var clicks = 0, late = 0
    /// Clicks made the old way, at once: the engine did not run yet.
    public var old = 0
    public var delay: Double?, buffer: Double?

    public init() {}

    /// "wheel clicks: 14, 0 late, 1 at once, delay 30.0 ms, buffer 10.0 ms"; nil with no click.
    public var line: String? {
        guard clicks > 0 else { return nil }
        func ms(_ x: Double?) -> String { x.map { String(format: "%.1f ms", $0 * 1000) } ?? "-" }
        return "wheel clicks: \(clicks), \(late) late, \(old) at once, delay \(ms(delay)), buffer \(ms(buffer))"
    }
}
