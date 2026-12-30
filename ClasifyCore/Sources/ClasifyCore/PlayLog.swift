import Foundation
import Synchronization

/// CLA-230 (Jason's OK 23:00 JST 12-12): the iPhone app's play log, for play faults that CI
/// cannot show. It keeps the last `capacity` lines in memory only: no file, nothing is sent on
/// its own, no analytics. About's Report a Problem shares `text` through the iOS share sheet.
/// It is off until the app calls `start`. #836: the Mac app starts it too, with a copy of each
/// line to the system log (`start(echo:)`); it shows nothing there either. Never log a
/// token, the music user token or an email, nor a name or an ID (CLA-452): `PlayLogNumbers.swift`
/// has the forms for a song, an entry, a playlist, a title and an error.
public final class PlayLog: Sendable {
    /// The one log of the app. The Store, the player and the library write here.
    public static let shared = PlayLog()

    public let capacity: Int
    private struct Lines {
        var on = false
        /// #836: the Mac's copy of each line to the system log (`start(echo:)`), or nil.
        var echo: (@Sendable (_ line: String, _ names: Bool) -> Void)?
        var ring: [String] = []
        var next = 0  // where the next line goes once the ring is full
        var numbers: [Kind: [String: Int]] = [:]  // CLA-452
    }
    private let lines = Mutex(Lines())

    public init(capacity: Int = 500) { self.capacity = max(capacity, 1) }

    /// Turns the log on. The iPhone app calls it once, at start. #836: the Mac app calls it with
    /// `echo`, which gets each line and whether it carries a song, artist or playlist name
    /// (`carriesNames`), so the Mac's `log stream` shows the lines.
    public func start(echo: (@Sendable (_ line: String, _ names: Bool) -> Void)? = nil) {
        lines.withLock { $0.on = true; $0.echo = echo }
    }

    enum Kind { case song, entry, playlist }

    /// CLA-452: "#3" for the third thing of its kind that the log met; the same one keeps its number.
    func number(_ kind: Kind, _ id: String) -> String {
        lines.withLock { l in
            let n = l.numbers[kind]?[id] ?? (l.numbers[kind]?.count ?? 0) + 1
            l.numbers[kind, default: [:]][id] = n
            return "#\(n)"
        }
    }

    public var isOn: Bool { lines.withLock { $0.on } }

    /// Adds one line, "HH:mm:ss.SSS event", in local time. The event text is built only when the
    /// log is on. When full, the oldest line goes.
    public func add(_ event: @autoclosure () -> String, at date: Date = Date()) {
        guard isOn else { return }
        let text = event()
        let line = Self.time(date) + " " + text
        let echo = lines.withLock { l in
            if l.ring.count < capacity {
                l.ring.append(line)
            } else {
                l.ring[l.next] = line
                l.next = (l.next + 1) % capacity
            }
            return l.echo
        }
        echo?(line, Self.carriesNames(text))
    }

    /// CLA-452: no line carries a name now; this stays as a guard. #836: the lines about one song or playlist, which the Mac's system log
    /// keeps private: the player's one-song queue and poll entry lines, and every "playlist …"
    /// line except the fixed-word ones in `playlistWords` (a line in one of the name forms is
    /// private even when the name starts like a fixed line). Every other line has only counts,
    /// numbers, times and step names.
    public static func carriesNames(_ event: String) -> Bool {
        if event.hasPrefix("poll entry ") { return true }
        if event.hasPrefix("player load ") && event.contains(" queue the one song ") { return true }
        guard event.hasPrefix("playlist ") else { return false }
        // The three forms with a name win over the fixed words, so a name that starts like a
        // fixed line stays private.
        if event.hasPrefix("playlist cover ") { return true }  // ArtworkLoader: "playlist cover <name>: …"
        if event.contains(": art ") && event.contains(", params ") { return true }
        if event.hasSuffix(": no song with a cover") || event.hasSuffix(": cover from its first song")
            || event.hasSuffix(": cover kept from the last read") { return true }
        return !playlistWords.contains { event.hasPrefix($0) }
    }

    /// The "playlist …" lines with no name in them.
    static let playlistWords = [
        "playlist list in: ", "playlist list not kept: ", "playlist covers from catalog data: ",
        "playlist covers: time limit hit, ", "playlist read with no name or no songs: ",
        "playlist song covers came late: one reread",
        // CLA-399 (log only): the Playlists panel's cover times (`HalfCoverWatch`).
        "playlist covers: rest -> first cover ", "playlist covers: late for a passed playlist, ",
    ]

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
