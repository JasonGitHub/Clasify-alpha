/// CLA-308 (Jason 👍 09:24 JST 12-15): how many decoded covers the cover loader keeps in its
/// NSCache. The Mac keeps 50 covers, as before. The phone counts bytes instead: Cover Flow's
/// read-ahead ring (61 small covers), its drawn covers (15 small, 5 large) and the menus did
/// not fit in 50, so a turn back read the same covers from disk again (build 90: 668 of 1651).
public enum CoverMemory {
    /// The phone's limit: 80 MB of decoded covers. A small cover (300 x 300 px, 4 bytes a
    /// pixel) costs about 0.36 MB, a large one (640 x 640 px) about 1.64 MB, so about 220 small
    /// covers fit. NSCache drops covers by itself when memory runs low.
    public static let phoneBytes = 80 * 1_000_000

    /// The Mac's limit, in covers (unchanged).
    public static let macCount = 50

    /// The NSCache limits: `count` covers (0 = no count limit) and `bytes` (0 = no byte limit).
    public static func limits(phone: Bool) -> (count: Int, bytes: Int) {
        phone ? (0, phoneBytes) : (macCount, 0)
    }

    /// A decoded cover's cost in the NSCache: its bytes in memory.
    public static func cost(bytesPerRow: Int, height: Int) -> Int {
        max(0, bytesPerRow) * max(0, height)
    }
}
