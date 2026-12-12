import Testing

@testable import ClasifyCore

/// CLA-233: the Apple Music player shuffles the queue itself, the picked song first.
@Suite struct QueueOrderTests {
    /// A fixed generator, so a test gives the same order each time.
    struct Fixed: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    @Test func shuffleOffKeepsTheListOrderFromThePickedRow() {
        var random = Fixed(state: 1)
        let order = QueueOrder.order(count: 5, start: 3, shuffle: false, using: &random)
        #expect(order.rows == [0, 1, 2, 3, 4] && order.start == 3)
    }

    @Test func shuffleOnPlaysThePickedRowFirstThenEveryOtherRowOnce() {
        var random = Fixed(state: 7)
        let order = QueueOrder.order(count: 765, start: 578, shuffle: true, using: &random)
        #expect(order.start == 0 && order.rows.first == 578)
        #expect(order.rows.count == 765 && Set(order.rows) == Set(0..<765))
        #expect(order.rows != [578] + (0..<765).filter { $0 != 578 })  // the rest is shuffled
    }

    @Test func shuffleTurnedOnDuringPlayKeepsTheSongThatPlays() {
        var random = Fixed(state: 3)
        let on = QueueOrder.order(count: 20, start: 7, shuffle: true, using: &random)
        #expect(on.rows[on.start] == 7)
        let off = QueueOrder.order(count: 20, start: 7, shuffle: false, using: &random)  // and off again
        #expect(off.rows[off.start] == 7 && off.rows == Array(0..<20))
    }

    @Test func oneSongAndBadRowsGiveSafeOrders() {
        var random = Fixed(state: 5)
        #expect(QueueOrder.order(count: 1, start: 0, shuffle: true, using: &random).rows == [0])
        #expect(QueueOrder.order(count: 0, start: 0, shuffle: true, using: &random).rows.isEmpty)
        #expect(QueueOrder.order(count: 3, start: 3, shuffle: false, using: &random).rows.isEmpty)
    }
}
