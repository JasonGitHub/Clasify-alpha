/// Set 139 fault 1 (log only, CTO OK 12-19): the cover loads of the first run's exit, from the exit
/// to the end of its fade. The main menu's covers may load then (once each); a cover that loads
/// more than once is the fault of 139 (the flow's covers loaded ~1700 times a second). One line
/// when the exit ends. Counts only: no names, no IDs.
public struct FirstRunExitLoads: Sendable {
    private var on = false
    private var loads = 0
    private var perCover: [String: Int] = [:]

    public init() {}

    /// The exit runs (`on`) or not. The line when it has just ended, else nil.
    public mutating func exit(_ running: Bool) -> String? {
        defer { on = running }
        guard on, !running else {
            if running, !on { loads = 0; perCover = [:] }
            return nil
        }
        let again = perCover.values.filter { $0 > 1 }
        return "first run exit: \(loads) cover load\(loads == 1 ? "" : "s"), "
            + "\(again.count) loaded more than once" + (again.max().map { " (most \($0) times)" } ?? "")
    }

    /// A cover load starts. Counted only while the exit runs.
    public mutating func started(_ coverID: String) {
        guard on else { return }
        loads += 1
        perCover[coverID, default: 0] += 1
    }
}
