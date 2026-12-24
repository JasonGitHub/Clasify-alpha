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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theModelGivesBuild116sNumbers") }

        let m = CoverFlowSpinModel()
        m.todaysRule = true  // before the fix of 12-17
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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onASlowerPhoneTodaysSpinWaitsLonger") }

        let fast = CoverFlowSpinModel(), slow = CoverFlowSpinModel()
        fast.todaysRule = true
        slow.todaysRule = true
        Self.slowPhone(slow)
        Self.jasonsSpin(fast)
        Self.jasonsSpin(slow)
        print("Spin model, slower phone: \(slow.flow.visit.line()); empty while moving \(slow.movingEmpty) of \(slow.movingShown)")
        #expect(slow.movingEmpty > fast.movingEmpty)
        #expect(slow.flow.visit.mostWaiting > fast.flow.visit.mostWaiting)
    }
}

/// CLA-308 (CTO 12-17): no load for a cover the strip only glides past. What he sees, in the model.
@Suite struct CoverFlowSpinFixTests {
    typealias Spin = CoverFlowSpinTests

    static func share(_ m: CoverFlowSpinModel) -> Double { Double(m.movingEmpty) / Double(max(1, m.movingShown)) }

    static func spin(today: Bool, slow: Bool = false) -> CoverFlowSpinModel {
        let m = CoverFlowSpinModel()
        m.todaysRule = today
        if slow { Spin.slowPhone(m) }
        Spin.jasonsSpin(m)
        return m
    }

    @Test func jasonsSpinShowsItsCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) jasonsSpinShowsItsCovers") }

        let today = Self.spin(today: true), m = Self.spin(today: false)
        print("Spin model, fixed: \(m.flow.visit.line()); \(m.flow.visit.restLine()); empty while moving \(m.movingEmpty) of \(m.movingShown) (today \(today.movingEmpty)); stops \(m.stops)")
        #expect(Self.share(today) > 0.05)  // today: about 11 %
        #expect(Self.share(m) <= 0.01)
        #expect(m.stops.allSatisfy { $0 <= 0.2 })  // every stop filled within 200 ms
        #expect(m.flow.visit.mostWaiting <= CoverFlowLoads.inFlight)
        #expect(m.flow.visit.diskLoads.count < today.flow.visit.diskLoads.count)
    }

    @Test func onASlowerPhoneTooTheCoversShow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onASlowerPhoneTooTheCoversShow") }

        let today = Self.spin(today: true, slow: true), m = Self.spin(today: false, slow: true)
        print("Spin model, fixed, slower phone: \(m.flow.visit.line()); empty while moving \(m.movingEmpty) of \(m.movingShown) (today \(today.movingEmpty)); longest shown empty \(m.longestShownEmpty)")
        #expect(Self.share(today) > 0.5)  // today: about 88 %
        #expect(Self.share(m) <= 0.13)  // measured 10 %
        #expect(m.longestShownEmpty <= 0.18)  // measured 0.13 s; today about 1 s
        #expect(m.flow.visit.mostWaiting <= CoverFlowLoads.inFlight)
    }

    /// At the stop: the middle's large cover first, then its small neighbors, then the other large ones.
    @Test func whereTheStripStopsTheMiddlesLargeCoverComesFirst() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) whereTheStripStopsTheMiddlesLargeCoverComesFirst") }

        let m = CoverFlowSpinModel(albums: 600, at: "M")
        m.run(until: 1)
        for _ in 0..<6 { m.wheel(-1); m.run(until: m.t + 1.0 / 15) }  // the 6th shows the letter
        m.wheel(-1)  // jumps to L
        m.run(until: m.t + 0.05)
        m.wheel(-1)  // jumps to K: no cover read there yet
        let stepAt = m.t, sel = m.s.top.sel
        #expect(m.arrivedAt["L\(Int(m.s.coverFlowAlbums[sel].id.dropFirst("spotify:album:".count))!)"] == nil)
        let number = { (k: Int) in Int(m.s.coverFlowAlbums[k].id.dropFirst("spotify:album:".count))! }
        m.run(until: stepAt + 0.5)
        let middle = m.arrivedAt["L\(number(sel))"].map { $0 - stepAt }
        let far = m.arrivedAt["c\(number(sel - 7))"].map { $0 - stepAt }
        print("Stop: middle large after \(middle ?? -1) s, the 7th small after \(far ?? -1) s")
        #expect(middle != nil && far != nil)
        #expect((middle ?? 1) <= 0.06)
        #expect((far ?? 1) <= 0.2)
        #expect((middle ?? 1) < (far ?? 0))
    }

    /// (a) A cover the strip glides past that is in memory still draws.
    @Test func aPassedCoverInMemoryStillDraws() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPassedCoverInMemoryStillDraws") }

        let m = CoverFlowSpinModel(albums: 600, at: "M")
        m.run(until: 1)  // M and its ring in memory
        let before = m.s.top.sel, openEmpty = m.emptyFrames
        // Down 6 fast steps (the 6th shows the letter), then 1 letter jump back up over M.
        for _ in 0..<6 { m.wheel(-1); m.run(until: m.t + 1.0 / 15) }
        m.run(until: m.t + 0.5)
        m.wheel(1)
        m.run(until: m.t + 1)
        // The places around M were read before the spin: none showed empty in the glide back.
        let empty = (before - 5...before + 5).map { (m.emptyFrames[$0] ?? 0) - (openEmpty[$0] ?? 0) }.reduce(0, +)
        #expect(empty == 0)
    }

    /// (b) 12 single steps a second with no letter: the glide lags the middle, and no cover shows
    /// empty more than today.
    @Test func twelveStepsASecondWithNoLetterShowNoNewEmptyCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) twelveStepsASecondWithNoLetterShowNoNewEmptyCovers") }

        func run(today: Bool) -> CoverFlowSpinModel {
            let m = CoverFlowSpinModel(albums: 600, at: "D")
            m.todaysRule = today
            m.run(until: 0.5)
            for _ in 0..<60 {
                m.wheel(1)
                m.run(until: m.t + 1.0 / 12)
            }
            m.run(until: m.t + 1)
            #expect(m.flow.visit.jumps == 0)  // no big letter
            return m
        }
        let today = run(today: true), m = run(today: false)
        #expect(m.movingEmpty <= today.movingEmpty)
        #expect(m.stops.allSatisfy { $0 <= 0.2 })
    }

    /// (c) A finger flick (CLA-306): the store's middle follows each crossing, so the strip shows
    /// it at once (no glide). Steps of the ⏭ kind (no letter), fast then slower.
    @Test func aFlickShowsNoNewEmptyCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFlickShowsNoNewEmptyCovers") }

        func run(today: Bool) -> CoverFlowSpinModel {
            let m = CoverFlowSpinModel(albums: 600, at: "D")
            m.todaysRule = today
            m.run(until: 0.5)
            var gap = 1.0 / 40
            while gap < 0.4 {
                m.flick()
                m.run(until: m.t + gap)
                gap *= 1.15
            }
            m.run(until: m.t + 1)
            return m
        }
        let today = run(today: true), m = run(today: false)
        #expect(m.movingEmpty <= today.movingEmpty)
        #expect(m.stops.allSatisfy { $0 <= 0.2 })
    }

    /// (d) Cover Flow opened on a playing album: its covers and the playing song's load at once.
    @Test func openedOnThePlayingAlbumItsCoversLoad() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) openedOnThePlayingAlbumItsCoversLoad") }

        let m = CoverFlowSpinModel(albums: 600, playing: 300)
        m.run(until: 0.3)
        #expect(m.arrivedAt["L300"] != nil && m.arrivedAt["c300"] != nil)
        #expect(m.stops.allSatisfy { $0 <= 0.2 })
    }

    /// (e) The hand-over to Now Playing (the cover flight) has the middle's large cover.
    @Test func atAStopTheMiddlesLargeCoverIsInMemoryForTheFlight() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) atAStopTheMiddlesLargeCoverIsInMemoryForTheFlight") }

        let m = Self.spin(today: false)
        let middle = Int(m.s.coverFlowAlbums[m.s.top.sel].id.dropFirst("spotify:album:".count))!
        #expect(m.image("L\(middle)"))
    }
}
