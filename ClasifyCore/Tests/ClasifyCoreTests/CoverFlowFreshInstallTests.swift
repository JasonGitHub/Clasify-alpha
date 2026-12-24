import Testing
@testable import ClasifyCore

/// GitHub #1114 (P2, build 129 log, 17:34 JST 12-18): on mobile data right after a fresh install,
/// Cover Flow drew 128 covers empty, 57 blank at rest, the longest blank 1958 ms. In the model
/// (`CoverFlowSpinModel` with `network`): no cover on disk and no small copy yet, so every cover
/// Cover Flow shows is fetched. The loader's line runs at most `CoverFlowLoads.inFlight` (6) Cover
/// Flow loads at a time, a limit made for the disk (build 90: 135 loads in one disk line). On the
/// network a fetch waits mostly on the round trip, not on the phone.
@Suite struct CoverFlowFreshInstallTests {
    /// Cover Flow opens at rest, with no cover on disk; the model runs 4 s.
    static func open(network: Double) -> CoverFlowSpinModel {
        let m = CoverFlowSpinModel(albums: 600, at: "M", network: network)
        m.run(until: 4)
        return m
    }

    /// RED on main (the proof): at a 0.4 s fetch, the covers a person sees at rest should all show
    /// about one fetch after Cover Flow opens. The line holds them to 6 at a time, so they show
    /// in rounds of 6 (15 drawn small covers and the middle's large one ahead of them: 3 rounds).
    @Test func onASlowNetworkTheShownCoversWaitInRoundsOfSix() {
        let fetch = 0.4
        let m = Self.open(network: fetch)
        let blank = m.stops.first ?? .infinity
        print("#1114 fresh install, fetch \(fetch) s: every shown cover in \(String(format: "%.3f", blank)) s; longest shown blank \(String(format: "%.3f", m.longestShownEmpty)) s; most fetches at once \(m.mostFetching) (line limit \(CoverFlowLoads.inFlight)); empty at rest \(m.restEmpty) of \(m.restShown) frame covers")
        #expect(m.mostFetching <= CoverFlowLoads.inFlight, "the line's limit holds the fetches")
        #expect(blank <= fetch + 0.15, "the shown covers took \(blank) s at a \(fetch) s fetch")
    }

    /// The same Cover Flow with every cover on disk (a later launch): the line is no wait there.
    @Test func withTheCoversOnDiskTheyShowAtOnce() {
        let m = CoverFlowSpinModel(albums: 600, at: "M")
        m.run(until: 4)
        let blank = m.stops.first ?? .infinity
        print("#1114 covers on disk: every shown cover in \(String(format: "%.3f", blank)) s")
        #expect(blank < 0.3)
    }
}
