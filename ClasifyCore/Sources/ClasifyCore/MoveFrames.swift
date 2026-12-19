import Foundation

/// CLA-304 (Jason's OK 14:06 JST 12-14, log only): one play log line per screen move on the
/// iPhone, to see if the moves draw at 120 Hz. The times are the frames that SwiftUI makes for the
/// move (the skin's probe), not the frames the screen showed: a frame the render server drops
/// later is still counted. The line has no song, album or artist names.
public enum MoveFrames {
    /// The move's name in the line.
    public static func name(_ move: NavMove, forward: Bool) -> String {
        switch move {
        case .push: forward ? "push" : "pop"
        case .doors: forward ? "doors open" : "doors close"
        case .flip: "flip"
        case .fly: forward ? "fly" : "fly back"
        case .fade: "fade"
        }
    }

    /// "move push: 221 ms, 27 frames, 118 fps, longest gap 9 ms, screen max 120, low power no".
    /// Low Power Mode holds the screen at 60 Hz (CLA-304 study). `times` are
    /// the frame times in seconds, oldest first. The length runs from the first frame to the last,
    /// and the rate is the frame steps in that length. With fewer than 2 frames there is no rate
    /// and no gap ("-").
    /// CLA-364: with `request`, the line ends with what the move asked and the display link's
    /// frame period seen during it: "..., asked 120 yes, display 8.3 ms".
    /// Move-120 probe (plan 2, S3): with `device`, the phone's heat and Reduce Motion follow
    /// low power: "..., low power no, thermal nominal, reduce motion no".
    /// Move-120 plan 3b (CTO 12-19): when the move's drawn steps were measured (`drawnTimes`, at
    /// least 2), the frames, fps and longest gap count those: what the screen drew, not the frames
    /// SwiftUI made for the move (build 138: "17 frames, 60 fps" while 33 steps were drawn).
    /// Click lab (log only): with `movesOff`, the line ends with that switch's state (before any
    /// slow steps): "..., moves off the clock off".
    /// Smooth moves PR 1 (log only): with `note` (`MainWork.note`), the line ends with the two
    /// longest steps and the work in each: "...; slow steps 96 ms at +120 ms (send tracksRefreshed
    /// 41.2 ms, draw 30.1 ms, main tasks 12.0 ms, other 0.4 ms), 17 ms at +300 ms (...)".
    public static func line(_ name: String, times: [Double], screenMax: Int, lowPower: Bool,
                            device: Device? = nil, request: FrameRateRequest.MoveReport? = nil,
                            note: ((Double, Double) -> String)? = nil, movesOff: Bool? = nil) -> String {
        let times = (request?.drawnTimes).flatMap { $0.count >= 2 ? $0 : nil } ?? times
        var end = "screen max \(screenMax), low power \(lowPower ? "yes" : "no")"
        if let device { end += ", thermal \(device.thermal), reduce motion \(device.reduceMotion ? "yes" : "no")" }
        if let request {
            let display = request.period.map { String(format: "%.1f", $0 * 1000) } ?? "-"
            end += ", \(request.asked.text), display \(display) ms"
            if let ticks = request.ticks { end += ", link ticks \(ticks)" }
            if let drawn = request.drawn { end += ", drawn steps \(drawn)" }
            if request.clocked { end += ", clocked yes" }  // move-120 plan 3
        }
        // The Click lab switch "Screen moves off the clock" (log only; remove before 1.0).
        if let movesOff { end += ", moves off the clock \(movesOff ? "on" : "off")" }
        let count = "\(times.count) frame\(times.count == 1 ? "" : "s")"
        guard let first = times.first, let last = times.last, times.count > 1, last > first else {
            return "move \(name): 0 ms, \(count), - fps, longest gap - ms, \(end)"
        }
        let length = last - first
        let gap = zip(times, times.dropFirst()).map { $1 - $0 }.max() ?? 0
        let fps = Int((Double(times.count - 1) / length).rounded())
        var slow = ""
        if let note {
            let steps = FirstRunFrames.longestSteps(times, count: 2).map { i in
                "\(ms(times[i + 1] - times[i])) ms at +\(ms(times[i + 1] - first)) ms \(note(times[i], times[i + 1]))"
            }
            slow = "; slow steps " + steps.joined(separator: ", ")
        }
        return "move \(name): \(ms(length)) ms, \(count), \(fps) fps, longest gap \(ms(gap)) ms, \(end)" + slow
    }

    /// The hidden Click lab switches (log only, CTO 12-19, after a log with pushes at 60 fps and
    /// "Screen moves off the clock" left on). One line when the app becomes active and when a
    /// switch changes. Remove with the switches before 1.0.
    public static func switchesLine(clock60: Bool, movesOff: Bool) -> String {
        "click lab switches: strip on clock at 60 Hz \(clock60 ? "on" : "off"), "
            + "screen moves off the clock \(movesOff ? "on" : "off")"
    }

    /// Move-120 probe: the phone's state that can hold the screen at 60 besides Low Power Mode.
    public struct Device: Sendable, Equatable {
        /// "nominal", "fair", "serious" or "critical" (`ProcessInfo.thermalState`).
        public var thermal: String
        public var reduceMotion: Bool

        public init(thermal: String, reduceMotion: Bool) {
            self.thermal = thermal
            self.reduceMotion = reduceMotion
        }
    }

    private static func ms(_ seconds: Double) -> Int { Int((seconds * 1000).rounded()) }
}
