/// CLA-233: the order in which the Apple Music player's queue plays a list, as rows of the list.
/// With a big queue, MusicKit did not start on the queue's start entry: it played another song
/// first (its own shuffle, or entry 0 with Shuffle off) and swapped in a new queue seconds later
/// (Jason's iPhone logs). So the picked song is always entry 0 of the queue that we give, and
/// we shuffle the list ourselves, with MusicKit's shuffle off.
public enum QueueOrder {
    /// What the order depends on. Repeat All counts only with Shuffle off: then the queue wraps
    /// to the list's top. With Shuffle on, Repeat All wraps the shuffled order.
    public struct Shape: Sendable, Equatable {
        public var shuffle: Bool
        public var repeatAll: Bool

        public init(shuffle: Bool, repeatMode: RepeatMode) {
            self.shuffle = shuffle
            repeatAll = !shuffle && repeatMode == .all
        }
    }

    /// The queue's rows, `start` always first. Shuffle on: then every other row once, in random
    /// order. Shuffle off: the rest of the list after `start`; with Repeat All, then the rows
    /// before `start` too, so the queue's wrap and Prev follow the list as before.
    public static func order<R: RandomNumberGenerator>(count: Int, start: Int, shape: Shape, using random: inout R) -> [Int] {
        guard count > 0, (0..<count).contains(start) else { return [] }
        if shape.shuffle { return [start] + (0..<count).filter { $0 != start }.shuffled(using: &random) }
        return Array(start..<count) + (shape.repeatAll ? Array(0..<start) : [])
    }

    /// Prev while the queue's first song plays, with no earlier entry in the queue: Shuffle off,
    /// no Repeat All, and the queue started after the list's top. The row to queue again from,
    /// so Prev goes up the list as before; nil when the queue's own Prev is right.
    public static func prevRow(playing: Int, first: Int, shape: Shape) -> Int? {
        guard !shape.shuffle, !shape.repeatAll, playing == first, first > 0 else { return nil }
        return first - 1
    }
}
