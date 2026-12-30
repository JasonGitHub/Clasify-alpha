/// CLA-375 (log only): the play log text of one traced screen move on the iPhone (the phone's
/// `MoveTrace`). One line per move (Jason's ok 14:50 JST 2026-12-30). Only the Simulator walk
/// also gets every tick and side: its `bounce` check (scripts/simwalk/check.py) reads them.
public enum MoveTraceText {
    /// One display tick: ms from the move's start, and the drawn places at it.
    public struct Tick: Sendable, Equatable {
        public var at: Int
        public var places: String

        public init(at: Int, places: String) {
            self.at = at
            self.places = places
        }
    }

    /// "move trace push: seq 3, clocked yes, length 280 ms, ticks 39, sides 320, longest step
    /// 26 ms to 27 ms: e -161.6 s 24.3". With fewer than 2 ticks there is no step.
    public static func summary(_ name: String, seq: Int, clocked: Bool, length: Double, ticks: [Tick], sides: Int) -> String {
        var line = "move trace \(name): seq \(seq), clocked \(LogText.yesNo(clocked)), length \(LogText.ms(length)) ms, "
            + "ticks \(ticks.count), sides \(sides)"
        let steps = zip(ticks, ticks.dropFirst()).map { (length: $1.at - $0.at, end: $1) }
        if let worst = steps.max(by: { $0.length < $1.length }) {
            line += ", longest step \(worst.length) ms to \(worst.end.at) ms: \(worst.end.places)"
        }
        return line
    }

    /// The Simulator walk's lines after the summary: "move trace push seq 3 ticks 1 of 2: ...".
    public static func details(_ name: String, seq: Int, ticks: [Tick], sides: [String]) -> [String] {
        [("ticks", ticks.map { "\($0.at) \($0.places)" }), ("sides", sides)].flatMap { part, entries in
            let chunks = chunks(entries)
            return chunks.enumerated().map { "move trace \(name) seq \(seq) \(part) \($0 + 1) of \(chunks.count): \($1)" }
        }
    }

    /// The entries in lines of at most `width` characters, so no log line is cut.
    static func chunks(_ entries: [String], width: Int = 800) -> [String] {
        var out: [String] = [], line = ""
        for entry in entries {
            if !line.isEmpty, line.count + entry.count + 2 > width {
                out.append(line)
                line = ""
            }
            line += line.isEmpty ? entry : "; " + entry
        }
        if !line.isEmpty { out.append(line) }
        return out
    }
}
