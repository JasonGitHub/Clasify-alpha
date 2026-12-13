import Testing

@testable import ClasifyCore

/// CLA-233: the picked song is always the first entry of the Apple Music queue.
@Suite struct QueueOrderTests {
    /// A fixed generator, so a test gives the same order each time.
    struct Fixed: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    let off = QueueOrder.Shape(shuffle: false, repeatMode: .off)
    let all = QueueOrder.Shape(shuffle: false, repeatMode: .all)
    let on = QueueOrder.Shape(shuffle: true, repeatMode: .off)

    @Test func shuffleOffPlaysFromThePickToTheListEnd() {
        var random = Fixed(state: 1)
        #expect(QueueOrder.order(count: 5, start: 3, shape: off, using: &random) == [3, 4])
        #expect(QueueOrder.order(count: 5, start: 0, shape: off, using: &random) == [0, 1, 2, 3, 4])
        let one = QueueOrder.Shape(shuffle: false, repeatMode: .one)
        #expect(QueueOrder.order(count: 5, start: 3, shape: one, using: &random) == [3, 4])
    }

    @Test func shuffleOffWithRepeatAllWrapsToTheListTop() {
        var random = Fixed(state: 1)
        #expect(QueueOrder.order(count: 5, start: 3, shape: all, using: &random) == [3, 4, 0, 1, 2])
    }

    @Test func shuffleOnPlaysThePickFirstThenEveryOtherRowOnce() {
        var random = Fixed(state: 7)
        let rows = QueueOrder.order(count: 765, start: 578, shape: on, using: &random)
        #expect(rows.first == 578 && rows.count == 765 && Set(rows) == Set(0..<765))
        #expect(rows != [578] + (0..<765).filter { $0 != 578 })  // the rest is shuffled
    }

    @Test func repeatAllCountsOnlyWithShuffleOff() {
        #expect(QueueOrder.Shape(shuffle: true, repeatMode: .all) == on)
        #expect(all != off && QueueOrder.Shape(shuffle: false, repeatMode: .one) == off)
    }

    @Test func prevOnTheFirstEntryGoesUpTheListOnlyWhenTheQueueHasNoEarlierSong() {
        #expect(QueueOrder.prevRow(playing: 82, first: 82, shape: off) == 81)
        #expect(QueueOrder.prevRow(playing: 83, first: 82, shape: off) == nil)  // the queue has 82
        #expect(QueueOrder.prevRow(playing: 0, first: 0, shape: off) == nil)  // the list's top
        #expect(QueueOrder.prevRow(playing: 82, first: 82, shape: all) == nil)  // wraps to row 81
        #expect(QueueOrder.prevRow(playing: 82, first: 82, shape: on) == nil)  // MusicKit's Prev
    }

    @Test func oneSongAndBadRowsGiveSafeOrders() {
        var random = Fixed(state: 5)
        #expect(QueueOrder.order(count: 1, start: 0, shape: on, using: &random) == [0])
        #expect(QueueOrder.order(count: 0, start: 0, shape: on, using: &random).isEmpty)
        #expect(QueueOrder.order(count: 3, start: 3, shape: off, using: &random).isEmpty)
    }

    // CLA-242: the first queue is the picked song and the next rows; the rest comes after.
    @Test func aBigOrderStartsWithTheWindowAndKeepsTheRestInOrder() {
        let order = Array((0..<765).reversed())
        let (start, rest) = QueueOrder.split(order)
        #expect(start == Array(order.prefix(25)))
        #expect(rest == Array(order.dropFirst(25)))
        #expect(start.first == 764)  // the picked song stays first
        #expect(start + rest == order)
    }

    @Test func aSmallOrderStartsWhole() {
        #expect(QueueOrder.split([4, 5, 6]) == (start: [4, 5, 6], rest: []))
        #expect(QueueOrder.split(Array(0..<25)).rest.isEmpty)
        #expect(QueueOrder.split(Array(0..<26)).rest == [25])
        #expect(QueueOrder.split([]) == (start: [], rest: []))
    }

    @Test func aWindowOfOneOrLessStartsWithThePickedSongAlone() {
        #expect(QueueOrder.split([7, 1, 2], window: 1) == (start: [7], rest: [1, 2]))
        #expect(QueueOrder.split([7, 1, 2], window: 0) == (start: [7], rest: [1, 2]))
    }

    // CLA-243: the entries are written only when MusicKit shows what we queued.
    @Test func theQueueIsWrittenOnlyWhenItShowsWhatWeQueued() {
        #expect(QueueOrder.settle(queued: 25, seen: 25, waitedMs: 0) == .write)
        #expect(QueueOrder.settle(queued: 25, seen: 25, waitedMs: 20_000) == .write)
        #expect(QueueOrder.settle(queued: 25, seen: 1, waitedMs: 0) == .wait)  // build 31: 1 of 25
        #expect(QueueOrder.settle(queued: 25, seen: 26, waitedMs: 500) == .wait)
        #expect(QueueOrder.settle(queued: 25, seen: 0, waitedMs: 9_999) == .wait)
    }

    @Test func aQueueThatDoesNotSettleIsLeftAloneAfterTheLimit() {
        #expect(QueueOrder.settle(queued: 25, seen: 1, waitedMs: QueueOrder.settleLimitMs) == .giveUp)
        #expect(QueueOrder.settle(queued: 25, seen: 1, waitedMs: 60_000) == .giveUp)
    }
}
