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

    /// CLA-242: how many rows of the order the first queue holds. With the 765-song queue,
    /// `prepareToPlay` timed out (MPMusicPlayerControllerErrorDomain 6, ~9 s after the queue was
    /// set) in 2 of 4 loads of Jason's build 29 log. So the player starts with the picked song
    /// and the next rows, and adds the rest while the song plays. Build 33: prepareToPlay took
    /// 548 ms for 25 list neighbours but 3.7-4.5 s for 25 shuffled songs, so the first queue is
    /// the picked song alone, and the first top-up adds the next rows once it plays.
    public static let startWindow = 1

    /// CLA-242: the order split into the first queue (at most `window` rows, the picked song
    /// first) and the rest, which the player adds to the queue after the start.
    public static func split(_ order: [Int], window: Int = startWindow) -> (start: [Int], rest: [Int]) {
        let size = max(1, window)
        return (Array(order.prefix(size)), Array(order.dropFirst(size)))
    }

    /// CLA-243: what the player does before it writes the queue's entries (add the rest, or
    /// reorder). Build 31: 1.7 s after a 25-entry queue, MusicKit's `entries` still showed 1
    /// entry while it resolved the others. Writing from that view replaced the real queue, and
    /// the song stopped. So the player writes only when the entries it sees are the entries it
    /// queued, waits otherwise, and gives up after `settleLimitMs`.
    public enum SettleStep: Sendable, Equatable { case write, wait, giveUp }

    public static let settleLimitMs = 10_000

    public static func settle(queued: Int, seen: Int, waitedMs: Int) -> SettleStep {
        if seen == queued { return .write }
        return waitedMs >= settleLimitMs ? .giveUp : .wait
    }

    /// CLA-245: the player's queue grows in steps. Build 32: Next 1.4 s after a 740-song add
    /// changed no entry, and the song stopped 3 s later; Next after a 101-song add worked
    /// (build 31). So the queue gets `topUpStep` more rows when the song that plays is within
    /// `topUpNear` entries of the queue's end.
    public static let topUpStep = 25
    public static let topUpNear = 5

    /// CLA-245: whether to add rows now: rows of the order are not queued yet, and at most
    /// `topUpNear` entries follow the current one (`index` in a queue of `entries`). Nil `index`
    /// (no current entry) adds nothing.
    public static func needsTopUp(count: Int, queued: Int, index: Int?, entries: Int) -> Bool {
        guard queued < count, let index, index >= 0 else { return false }
        return entries - 1 - index <= topUpNear
    }

    /// CLA-245: the rows of the order that the next top-up adds.
    public static func topUpRows(count: Int, queued: Int) -> Range<Int> {
        let from = min(max(queued, 0), count)
        return from..<min(from + topUpStep, count)
    }

    /// CLA-245: Prev on the queue's first entry with Repeat All (Shuffle on or off), while only
    /// part of the order is queued: MusicKit would wrap to the last queued entry, but the song
    /// before is the order's last row. That row, to queue again from; nil otherwise.
    public static func wrapRow(order: [Int], queued: Int, index: Int?, repeatAll: Bool) -> Int? {
        guard repeatAll, queued < order.count, index == 0 else { return nil }
        return order.last
    }
}
