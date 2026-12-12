/// CLA-233: the order in which a player's queue plays a list, as rows of the list. With a big
/// queue, MusicKit's own shuffle did not start on the picked song (Jason's iPhone logs), so the
/// Apple Music player shuffles the list itself and keeps MusicKit's shuffle off: the queue that
/// it gives is the queue that plays.
public enum QueueOrder {
    /// Shuffle off: every row in list order, starting at `start`, so Prev goes back up the list.
    /// Shuffle on: `start` first, then every other row once, in random order. Used for a load
    /// (the picked row) and for Shuffle turned on or off during play (the row that plays now).
    public static func order<R: RandomNumberGenerator>(count: Int, start: Int, shuffle: Bool, using random: inout R) -> (rows: [Int], start: Int) {
        guard count > 0, (0..<count).contains(start) else { return ([], 0) }
        guard shuffle else { return (Array(0..<count), start) }
        let rest = (0..<count).filter { $0 != start }.shuffled(using: &random)
        return ([start] + rest, 0)
    }
}
