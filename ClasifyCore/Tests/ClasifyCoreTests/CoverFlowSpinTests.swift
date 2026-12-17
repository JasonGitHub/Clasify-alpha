import Testing
@testable import ClasifyCore

/// CLA-308: the fast long spin of build 116 (Jason, 14:03 JST 12-17), in the model
/// (`CoverFlowSpinModel`).
@Suite struct CoverFlowSpinTests {
    /// Jason's touch: 84 wheel steps in about 12 s. A fast burst of 6 steps shows the big
    /// letter, then a step every 0.14 s jumps a letter: 42 steps from T toward the start, then 42
    /// back up. Then the strip rests 2 s.
    static func jasonsSpin(_ m: CoverFlowSpinModel) {
        var at = 0.5
        for (i, d) in (Array(repeating: -1, count: 42) + Array(repeating: 1, count: 42)).enumerated() {
            m.run(until: at)
            m.wheel(d)
            at += i % 42 < 6 ? 1.0 / 15 : 0.14
        }
        m.run(until: at + 2)
    }

    /// The disk and decode times of a slower phone: 2.5 x the disk read, 2 x the decode.
    static func slowPhone(_ m: CoverFlowSpinModel) {
        m.diskRead *= 2.5
        m.decode *= 2
    }

    /// The model is true: today's decisions give build 116's visit line, in order of size
    /// (116: 1978 loads, read again 896, most waiting 43, taken off the line 153, 70 drawn empty).
    @Test func theModelGivesBuild116sNumbers() {
        let m = CoverFlowSpinModel()
        Self.jasonsSpin(m)
        let v = m.flow.visit
        print("Spin model: \(v.line()); \(v.restLine()); empty while moving \(m.movingEmpty) of \(m.movingShown)")
        #expect((1000...4000).contains(v.diskLoads.count))
        #expect((0.3...0.6).contains(Double(v.readAgain) / Double(v.diskLoads.count)))
        #expect((20...100).contains(v.mostWaiting))
        #expect((40...400).contains(v.takenOff))
        #expect((30...150).contains(v.loading + v.notStarted + v.dropped))
        let median = CoverFlowVisitLog.median(v.diskLoads)
        #expect((0.015...0.05).contains(median))  // 116: 27 ms
        #expect(v.jumps > 20)  // the big letter jumped
        m.close()
        #expect(m.log.count == 3 && m.log[1] == v.line())
    }

    /// The same spin on a slower phone: today the covers wait much longer.
    @Test func onASlowerPhoneTodaysSpinWaitsLonger() {
        let fast = CoverFlowSpinModel(), slow = CoverFlowSpinModel()
        Self.slowPhone(slow)
        Self.jasonsSpin(fast)
        Self.jasonsSpin(slow)
        print("Spin model, slower phone: \(slow.flow.visit.line()); empty while moving \(slow.movingEmpty) of \(slow.movingShown)")
        #expect(slow.movingEmpty > fast.movingEmpty)
        #expect(slow.flow.visit.mostWaiting > fast.flow.visit.mostWaiting)
    }
}
