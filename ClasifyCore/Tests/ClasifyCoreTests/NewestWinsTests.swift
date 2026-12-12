import Testing

@testable import ClasifyCore

/// CLA-202: a fast scrub on Apple Music jumps once, to the newest place.
@MainActor @Suite struct NewestWinsTests {
    final class Ran { var values: [Double] = [] }

    /// A fake sleep that returns at once: the wait ends at the next turn of the main actor.
    func make(_ ran: Ran) -> NewestWins<Double> {
        NewestWins(wait: 0.2, sleep: { _ in }) { ran.values.append($0) }
    }

    func settle() async { for _ in 0..<20 { await Task.yield() } }

    @Test func aFastRunOfAsksRunsOnlyTheNewestOnceItRests() async {
        let ran = Ran(), seek = make(ran)
        seek.ask(10); seek.ask(15); seek.ask(20)
        #expect(ran.values.isEmpty && seek.value == 20)  // nothing runs during the turn
        await settle()
        #expect(ran.values == [20] && seek.value == nil)
    }

    @Test func flushRunsTheNewestAskNowAndOnlyOnce() async {
        let ran = Ran(), seek = make(ran)
        seek.ask(30); seek.ask(35)
        seek.flush()  // a play or pause right after the turn
        #expect(ran.values == [35])
        await settle()
        #expect(ran.values == [35])  // the wait does not run it again
        seek.flush()
        #expect(ran.values == [35])  // nothing is waiting
    }

    @Test func cancelDropsTheAsk() async {
        let ran = Ran(), seek = make(ran)
        seek.ask(40)
        seek.cancel()  // a new song, a skip or a stop
        #expect(seek.value == nil)
        await settle()
        #expect(ran.values.isEmpty)
    }

    @Test func eachRestRunsItsOwnNewestAsk() async {
        let ran = Ran(), seek = make(ran)
        seek.ask(5)
        await settle()
        seek.ask(50); seek.ask(55)
        await settle()
        #expect(ran.values == [5, 55])
    }
}
