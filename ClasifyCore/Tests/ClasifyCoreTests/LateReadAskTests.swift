import Testing
@testable import ClasifyCore

/// CLA-254: a playlist's song cover that comes after the list stopped waiting asks for one
/// reread; a read with no cover asks none; never a loop.
@Suite struct LateReadAskTests {
    @Test func aLateCoverAsksForOneReread() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLateCoverAsksForOneReread") }

        var ask = LateReadAsk()
        ask.waitEnded(stillReading: ["a"])
        let r1 = ask.readEnded("a", found: true)
        #expect(r1)
        #expect(ask.asked)
    }

    @Test func aReadThatEndedInTimeAsksNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReadThatEndedInTimeAsksNothing") }

        var ask = LateReadAsk()
        ask.waitEnded(stillReading: [])
        let r2 = ask.readEnded("a", found: true)
        #expect(!r2)  // the list had it already
    }

    @Test func aLateReadWithNoCoverAsksNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLateReadWithNoCoverAsksNothing") }

        var ask = LateReadAsk()
        ask.waitEnded(stillReading: ["a"])
        let r3 = ask.readEnded("a", found: false)
        #expect(!r3)
        #expect(!ask.asked && ask.late.isEmpty)
    }

    @Test func severalLateReadsAskOnceWhenTheLastEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) severalLateReadsAskOnceWhenTheLastEnds") }

        var ask = LateReadAsk()
        ask.waitEnded(stillReading: ["a", "b"])
        let r4 = ask.readEnded("a", found: true)
        #expect(!r4)  // "b" still runs
        let r5 = ask.readEnded("b", found: false)
        #expect(r5)  // the last one; "a" had a cover
    }

    @Test func theRereadsSlowReadsAskNoMoreUntilALogOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRereadsSlowReadsAskNoMoreUntilALogOut") }

        var ask = LateReadAsk()
        ask.waitEnded(stillReading: ["a"])
        let r6 = ask.readEnded("a", found: true)
        #expect(r6)
        ask.waitEnded(stillReading: ["a"])  // the reread was slow again
        let r7 = ask.readEnded("a", found: true)
        #expect(!r7)  // no loop
        ask.forget()
        ask.waitEnded(stillReading: ["a"])
        let r8 = ask.readEnded("a", found: true)
        #expect(r8)  // a new sign-in may ask once
    }
}
