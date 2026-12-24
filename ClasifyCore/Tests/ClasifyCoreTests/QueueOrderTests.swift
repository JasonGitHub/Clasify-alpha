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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) shuffleOffPlaysFromThePickToTheListEnd") }

        var random = Fixed(state: 1)
        #expect(QueueOrder.order(count: 5, start: 3, shape: off, using: &random) == [3, 4])
        #expect(QueueOrder.order(count: 5, start: 0, shape: off, using: &random) == [0, 1, 2, 3, 4])
        let one = QueueOrder.Shape(shuffle: false, repeatMode: .one)
        #expect(QueueOrder.order(count: 5, start: 3, shape: one, using: &random) == [3, 4])
    }

    @Test func shuffleOffWithRepeatAllWrapsToTheListTop() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) shuffleOffWithRepeatAllWrapsToTheListTop") }

        var random = Fixed(state: 1)
        #expect(QueueOrder.order(count: 5, start: 3, shape: all, using: &random) == [3, 4, 0, 1, 2])
    }

    @Test func shuffleOnPlaysThePickFirstThenEveryOtherRowOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) shuffleOnPlaysThePickFirstThenEveryOtherRowOnce") }

        var random = Fixed(state: 7)
        let rows = QueueOrder.order(count: 765, start: 578, shape: on, using: &random)
        #expect(rows.first == 578 && rows.count == 765 && Set(rows) == Set(0..<765))
        #expect(rows != [578] + (0..<765).filter { $0 != 578 })  // the rest is shuffled
    }

    @Test func repeatAllCountsOnlyWithShuffleOff() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) repeatAllCountsOnlyWithShuffleOff") }

        #expect(QueueOrder.Shape(shuffle: true, repeatMode: .all) == on)
        #expect(all != off && QueueOrder.Shape(shuffle: false, repeatMode: .one) == off)
    }

    @Test func prevOnTheFirstEntryGoesUpTheListOnlyWhenTheQueueHasNoEarlierSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) prevOnTheFirstEntryGoesUpTheListOnlyWhenTheQueueHasNoEarlierSong") }

        #expect(QueueOrder.prevRow(playing: 82, first: 82, shape: off) == 81)
        #expect(QueueOrder.prevRow(playing: 83, first: 82, shape: off) == nil)  // the queue has 82
        #expect(QueueOrder.prevRow(playing: 0, first: 0, shape: off) == nil)  // the list's top
        #expect(QueueOrder.prevRow(playing: 82, first: 82, shape: all) == nil)  // wraps to row 81
        #expect(QueueOrder.prevRow(playing: 82, first: 82, shape: on) == nil)  // MusicKit's Prev
    }

    @Test func oneSongAndBadRowsGiveSafeOrders() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) oneSongAndBadRowsGiveSafeOrders") }

        var random = Fixed(state: 5)
        #expect(QueueOrder.order(count: 1, start: 0, shape: on, using: &random) == [0])
        #expect(QueueOrder.order(count: 0, start: 0, shape: on, using: &random).isEmpty)
        #expect(QueueOrder.order(count: 3, start: 3, shape: off, using: &random).isEmpty)
    }

    // CLA-242: the first queue is the picked song alone; the rest comes after, in order.
    @Test func aBigOrderStartsWithThePickedSongAndKeepsTheRestInOrder() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBigOrderStartsWithThePickedSongAndKeepsTheRestInOrder") }

        let order = Array((0..<765).reversed())
        let (start, rest) = QueueOrder.split(order)
        #expect(start == [764])  // the picked song
        #expect(rest == Array(order.dropFirst()))
        #expect(start + rest == order)
        #expect(QueueOrder.split([42]) == (start: [42], rest: []))  // a list of one song
    }

    @Test func aWiderWindowStartsWithTheNextRowsToo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aWiderWindowStartsWithTheNextRowsToo") }

        let order = Array((0..<765).reversed())
        #expect(QueueOrder.split(order, window: 25).start == Array(order.prefix(25)))
        #expect(QueueOrder.split([4, 5, 6], window: 25) == (start: [4, 5, 6], rest: []))
        #expect(QueueOrder.split(Array(0..<26), window: 25).rest == [25])
        #expect(QueueOrder.split([]) == (start: [], rest: []))
    }

    @Test func aWindowOfOneOrLessStartsWithThePickedSongAlone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aWindowOfOneOrLessStartsWithThePickedSongAlone") }

        #expect(QueueOrder.split([7, 1, 2], window: 1) == (start: [7], rest: [1, 2]))
        #expect(QueueOrder.split([7, 1, 2], window: 0) == (start: [7], rest: [1, 2]))
    }

    // CLA-243: the entries are written only when MusicKit shows what we queued.
    @Test func theQueueIsWrittenOnlyWhenItShowsWhatWeQueued() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theQueueIsWrittenOnlyWhenItShowsWhatWeQueued") }

        #expect(QueueOrder.settle(queued: 25, seen: 25, waitedMs: 0) == .write)
        #expect(QueueOrder.settle(queued: 25, seen: 25, waitedMs: 20_000) == .write)
        #expect(QueueOrder.settle(queued: 25, seen: 1, waitedMs: 0) == .wait)  // build 31: 1 of 25
        #expect(QueueOrder.settle(queued: 25, seen: 26, waitedMs: 500) == .wait)
        #expect(QueueOrder.settle(queued: 25, seen: 0, waitedMs: 9_999) == .wait)
    }

    @Test func aQueueThatDoesNotSettleIsLeftAloneAfterTheLimit() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aQueueThatDoesNotSettleIsLeftAloneAfterTheLimit") }

        #expect(QueueOrder.settle(queued: 25, seen: 1, waitedMs: QueueOrder.settleLimitMs) == .giveUp)
        #expect(QueueOrder.settle(queued: 25, seen: 1, waitedMs: 60_000) == .giveUp)
    }

    // CLA-245: 25 more when the song is within 5 of the queue's end.
    @Test func theQueueGrowsOnlyNearItsEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theQueueGrowsOnlyNearItsEnd") }

        #expect(!QueueOrder.needsTopUp(count: 765, queued: 25, index: 0, entries: 25))  // a new start
        #expect(!QueueOrder.needsTopUp(count: 765, queued: 25, index: 18, entries: 25))  // 6 follow
        #expect(QueueOrder.needsTopUp(count: 765, queued: 25, index: 19, entries: 25))  // 5 follow
        #expect(QueueOrder.needsTopUp(count: 765, queued: 25, index: 24, entries: 25))  // the last one
        #expect(QueueOrder.needsTopUp(count: 765, queued: 1, index: 0, entries: 1))  // the one-song start
    }

    @Test func aFullQueueOrNoCurrentEntryAddsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFullQueueOrNoCurrentEntryAddsNothing") }

        #expect(!QueueOrder.needsTopUp(count: 765, queued: 765, index: 764, entries: 765))
        #expect(!QueueOrder.needsTopUp(count: 20, queued: 20, index: 19, entries: 20))
        #expect(!QueueOrder.needsTopUp(count: 765, queued: 25, index: nil, entries: 25))
    }

    /// CLA-326 (build 92): MusicKit played the one picked song but showed no current entry, so
    /// no top-up ran and Next ended the queue. With only our one picked song queued, that song
    /// is the one that plays: the next rows join.
    @Test func theOneSongStartGrowsWithNoCurrentEntry() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theOneSongStartGrowsWithNoCurrentEntry") }

        #expect(QueueOrder.needsTopUp(count: 767, queued: 1, index: nil, entries: 1))
        #expect(!QueueOrder.needsTopUp(count: 767, queued: 26, index: nil, entries: 26))  // after it: as before
        #expect(!QueueOrder.needsTopUp(count: 1, queued: 1, index: nil, entries: 1))  // a one-song list has no more
    }

    @Test func aTopUpAddsTheNextStepOfTheOrder() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTopUpAddsTheNextStepOfTheOrder") }

        #expect(QueueOrder.topUpRows(count: 765, queued: 25) == 25..<50)
        #expect(QueueOrder.topUpRows(count: 765, queued: 750) == 750..<765)  // the last, short step
        #expect(QueueOrder.topUpRows(count: 765, queued: 1) == 1..<26)
        #expect(QueueOrder.topUpRows(count: 765, queued: 765).isEmpty)
    }

    // CLA-245 (Codex on #745): from row 50 of 100 with Repeat All, 25 queued: Prev on the first
    // entry is row 49, the order's end, not row 74, the last queued one.
    @Test func prevWithRepeatAllOnAPartQueueWrapsToTheOrdersEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) prevWithRepeatAllOnAPartQueueWrapsToTheOrdersEnd") }

        var random = SystemRandomNumberGenerator()
        let order = QueueOrder.order(count: 100, start: 50, shape: .init(shuffle: false, repeatMode: .all), using: &random)
        #expect(QueueOrder.wrapRow(order: order, queued: 25, index: 0, repeatAll: true) == 49)
        #expect(QueueOrder.wrapRow(order: [7, 3, 9], queued: 2, index: 0, repeatAll: true) == 9)  // Shuffle on
    }

    @Test func prevKeepsMusicKitsWrapWhenItIsRight() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) prevKeepsMusicKitsWrapWhenItIsRight") }

        #expect(QueueOrder.wrapRow(order: [7, 3, 9], queued: 3, index: 0, repeatAll: true) == nil)  // all queued
        #expect(QueueOrder.wrapRow(order: [7, 3, 9], queued: 2, index: 1, repeatAll: true) == nil)  // not the first entry
        #expect(QueueOrder.wrapRow(order: [7, 3, 9], queued: 2, index: 0, repeatAll: false) == nil)
        #expect(QueueOrder.wrapRow(order: [7, 3, 9], queued: 2, index: nil, repeatAll: true) == nil)
    }
}
