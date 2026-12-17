/// Play log: memory line (Jason "Yes" 17:41 JST 12-17, log only, iPhone only). The app's own
/// memory as iOS judges it, the room left before iOS stops the app, and the covers the artwork
/// loader holds. Numbers only: no names, no IDs.
public enum MemoryLine {
    /// "memory: app 212 MB, free before limit 1480 MB, covers held 24, loading 3, why cover flow close".
    /// `footprint`: the app's physical footprint in bytes (nil: no reading, "-"). `available`:
    /// bytes left before the app's limit (`os_proc_available_memory`; 0 means no reading, "-").
    /// `held`: covers the loader keeps by strong reference (its NSCache has no count).
    /// `loading`: cover loads in flight. `why`: what wrote the line.
    public static func line(footprint: UInt64?, available: Int, held: Int, loading: Int, why: String) -> String {
        let app = footprint.map { String(megabytes(Double($0))) } ?? "-"
        let free = available > 0 ? String(megabytes(Double(available))) : "-"
        return "memory: app \(app) MB, free before limit \(free) MB, covers held \(held), loading \(loading), why \(why)"
    }

    /// Whole megabytes (1 MB = 1,048,576 bytes), rounded.
    private static func megabytes(_ bytes: Double) -> Int { Int((bytes / 1_048_576).rounded()) }

    /// The `why` of the line that goes with a battery line ("battery 5 min", "battery app background").
    public static func battery(_ why: String) -> String { "battery " + why }
    /// The `why` after Cover Flow's close lines.
    public static let coverFlowClose = "cover flow close"
    /// The `why` on iOS's memory warning.
    public static let memoryWarning = "memory warning"
    /// CLA-308 part 1: the `why` just before Cover Flow's small copies are made, and after.
    public static let smallCopiesStart = "small copies start"
    public static let smallCopiesBuilt = "small copies built"
}
