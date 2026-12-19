/// Smooth moves C2 (Jason's OK 19:38 JST 12-19): cover arrivals redraw the skins once per frame
/// while the phone's display link runs (a screen move, a move clock hold, a Cover Flow glide),
/// not once per cover: 45-67 covers land in a door open, and each redraw walks Cover Flow.
/// Covers are grouped, never held (CTO rule): a frame, the link's end or `maxWait` ends every
/// wait. With no link each arrival redraws at once, as before. The phone's cover loader
/// (`ArtworkLoader`) keeps the picture in memory before the arrival counts here.
public struct ArrivalBatch: Sendable, Equatable {
    /// The longest an arrival waits for its redraw when no frame comes (two 60 Hz frames).
    public static let maxWait = 0.034
    private var since: Double?

    public init() {}

    /// Arrivals wait for the next frame.
    public var waiting: Bool { since != nil }

    /// A cover arrived at `time`; `framed`: the display link runs. True: redraw now (also for
    /// the arrivals that waited). False: it waits for `frame`.
    public mutating func landed(at time: Double, framed: Bool) -> Bool {
        guard framed else {
            since = nil
            return true
        }
        if since == nil { since = time }
        return false
    }

    /// A display link frame, the link's end or the loader's `maxWait` timer. True: redraw now.
    public mutating func frame() -> Bool {
        guard since != nil else { return false }
        since = nil
        return true
    }

    /// An arrival has waited `maxWait` at `time`.
    public func overdue(at time: Double) -> Bool {
        since.map { time - $0 >= Self.maxWait } ?? false
    }
}
