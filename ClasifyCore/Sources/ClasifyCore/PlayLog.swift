import Foundation
import Synchronization

/// CLA-230 (Jason's OK 23:00 JST 12-12): the iPhone app's play log, for play faults that CI
/// cannot show. It keeps the last `capacity` lines in memory only: no file, nothing is sent on
/// its own, no analytics. About's Report a Problem shares `text` through the iOS share sheet.
/// It is off until the app calls `start`, so on the Mac every `add` does nothing. Never log a
/// token, the music user token or an email; titles and playlist names are fine.
public final class PlayLog: Sendable {
    /// The one log of the app. The Store, the player and the library write here.
    public static let shared = PlayLog()

    public let capacity: Int
    private struct Lines {
        var on = false
        var ring: [String] = []
        var next = 0  // where the next line goes once the ring is full
    }
    private let lines = Mutex(Lines())

    public init(capacity: Int = 500) { self.capacity = max(capacity, 1) }

    /// Turns the log on. The iPhone app calls it once, at start.
    public func start() { lines.withLock { $0.on = true } }

    public var isOn: Bool { lines.withLock { $0.on } }

    /// Adds one line, "HH:mm:ss.SSS event", in local time. The event text is built only when the
    /// log is on. When full, the oldest line goes.
    public func add(_ event: @autoclosure () -> String, at date: Date = Date()) {
        guard isOn else { return }
        let line = Self.time(date) + " " + event()
        lines.withLock { l in
            if l.ring.count < capacity {
                l.ring.append(line)
            } else {
                l.ring[l.next] = line
                l.next = (l.next + 1) % capacity
            }
        }
    }

    /// The lines, oldest first, one per line.
    public var text: String {
        lines.withLock { l in (l.ring[l.next...] + l.ring[..<l.next]).joined(separator: "\n") }
    }

    /// Milliseconds since `start`, for the lines that say how long a step took.
    public static func ms(since start: ContinuousClock.Instant) -> Int {
        let d = ContinuousClock.now - start
        return Int(d.components.seconds * 1000 + d.components.attoseconds / 1_000_000_000_000_000)
    }

    static func time(_ date: Date, in zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        let ms = (c.nanosecond ?? 0) / 1_000_000
        func two(_ n: Int?) -> String { String(format: "%02d", n ?? 0) }
        return "\(two(c.hour)):\(two(c.minute)):\(two(c.second)).\(String(format: "%03d", ms))"
    }
}
