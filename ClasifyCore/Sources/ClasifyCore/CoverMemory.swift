/// CLA-308 (Jason 👍 09:24 JST 12-15): how many decoded covers the cover loader keeps in its
/// NSCache. The Mac keeps 50 covers, as before. The phone counts bytes instead: Cover Flow's
/// read-ahead ring (61 small covers), its drawn covers (15 small, 5 large) and the menus did
/// not fit in 50, so a turn back read the same covers from disk again (build 90: 668 of 1651).
public enum CoverMemory {
    /// The phone's limit: 80 MB of decoded covers. A small cover (300 x 300 px, 4 bytes a
    /// pixel) costs about 0.36 MB, a large one (640 x 640 px) about 1.64 MB, so about 220 small
    /// covers fit. NSCache drops covers by itself when memory runs low.
    public static let phoneBytes = 80 * 1_000_000

    /// Cover memory way B (CTO 12-20; Jason's 150 log: the 80 MB held 45 covers of 1.75 MB, all
    /// large): the phone keeps its large covers in their own cache of 20 MB (about 11 covers: the 5
    /// near Cover Flow's middle and the last few passed), so they no longer push out the small ones.
    public static let phoneLargeBytes = 20 * 1_000_000

    /// A decoded cover with a side over this many pixels is large (the 640 px covers); the small
    /// covers are 300 px.
    public static let largeFrom = 400

    /// Whether a decoded cover of `width` x `height` pixels goes to the large cache.
    public static func isLarge(width: Int, height: Int) -> Bool { max(width, height) > largeFrom }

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
