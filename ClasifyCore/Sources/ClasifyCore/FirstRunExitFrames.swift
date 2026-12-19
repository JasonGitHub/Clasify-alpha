/// Build 140 exit flicker (log only, CTO OK 12-19): the frames of the first run's exit fade (until
/// the cards have faded out), and the frames in which a card that shows a cover had no picture in
/// memory, so it drew nothing (`FirstMusicView.drawFlow`). One line when the cards' fade ends.
/// Counts only: no names, no IDs.
public struct FirstRunExitFrames: Equatable, Sendable {
    private var last: Double?
    private var frames = 0, emptyFrames = 0, most = 0
    public private(set) var logged = false

    public init() {}

    /// One frame of the exit fade at `date` (the timeline's frame date: a body that runs again in
    /// the same frame counts once), with `emptyCards` cards drawn empty.
    public mutating func frame(at date: Double, emptyCards: Int) {
        guard !logged else { return }
        if date == last {
            most = max(most, emptyCards)
            return
        }
        last = date
        frames += 1
        if emptyCards > 0 { emptyFrames += 1 }
        most = max(most, emptyCards)
    }

    /// The line, once, when the cards' fade has ended.
    public mutating func end() -> String? {
        guard !logged else { return nil }
        logged = true
        return "first run exit frames: \(frames) drawn, \(emptyFrames) with a card empty (most \(most) card\(most == 1 ? "" : "s"))"
    }
}
