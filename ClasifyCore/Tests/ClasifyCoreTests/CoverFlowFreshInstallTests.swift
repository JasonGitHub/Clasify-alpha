import Testing
@testable import ClasifyCore

/// GitHub #1114 (P2, build 129 log, 17:34 JST 12-18): on mobile data right after a fresh install,
/// Cover Flow drew 128 covers empty, 57 blank at rest, the longest blank 1958 ms. In the model
/// (`CoverFlowSpinModel` with `network`): no cover on disk and no small copy yet, so every cover
/// Cover Flow shows is fetched. The loader's line runs at most `CoverFlowLoads.inFlight` (6) Cover
/// Flow loads at a time, a limit made for the disk (build 90: 135 loads in one disk line). On the
/// network a fetch waits mostly on the round trip, not on the phone.
@Suite struct CoverFlowFreshInstallTests {
    /// Way A (a proposal for the CTO and Jason, not built): network fetches get their own line
    /// limit; disk reads keep `CoverFlowLoads.inFlight`.
    static let wayALimit = 16

    static func f(_ x: Double) -> String { String(format: "%.3f", x) }
    /// Cover Flow opens at rest, with no cover on disk; the model runs 4 s.
    static func open(network: Double, wayA: Bool = false) -> CoverFlowSpinModel {
        let m = CoverFlowSpinModel(albums: 600, at: "M", network: network)
        if wayA { m.netLineLimit = Self.wayALimit }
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

    /// Way A at the first open: the shown covers in about one fetch, against today's rounds.
    @Test func wayAShowsTheFirstCoversInAboutOneFetch() {
        let fetch = 0.4
        let today = Self.open(network: fetch), a = Self.open(network: fetch, wayA: true)
        let t = today.stops.first ?? .infinity, w = a.stops.first ?? .infinity
        print("#1114 way A first open, fetch \(fetch) s: shown covers in \(Self.f(w)) s (today \(Self.f(t)) s); "
            + "fetches \(a.fetches) (today \(today.fetches)); most at once \(a.mostFetching) (today \(today.mostFetching))")
        #expect(w <= fetch + 0.15)
        #expect(w < t)
    }

    /// Way A in Jason's fast spin (84 steps in about 12 s, then 2 s at rest) on a fresh install:
    /// the blank covers and the fetches (the data), against today. Numbers for the PR.
    @Test func wayAInAFastSpin() {
        let fetch = 0.4
        let today = CoverFlowSpinModel(network: fetch), a = CoverFlowSpinModel(network: fetch)
        a.netLineLimit = Self.wayALimit
        CoverFlowSpinTests.jasonsSpin(today)
        CoverFlowSpinTests.jasonsSpin(a)
        for (name, m) in [("today", today), ("way A", a)] {
            print("#1114 fast spin, fetch \(fetch) s, \(name): fetches \(m.fetches), most at once \(m.mostFetching); "
                + "empty while moving \(m.movingEmpty) of \(m.movingShown); empty at rest \(m.restEmpty) of \(m.restShown); "
                + "longest shown blank \(Self.f(m.longestShownEmpty)) s; last rest blank \(Self.f(m.stops.last ?? -1)) s")
        }
        #expect(a.restEmpty <= today.restEmpty)
    }
}
