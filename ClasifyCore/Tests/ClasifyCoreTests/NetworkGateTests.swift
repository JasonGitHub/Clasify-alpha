import Testing
@testable import ClasifyCore

/// CLA-367: no catalog asks with no network; the lists read again when it comes back.
@Suite struct NetworkGateTests {
    @Test func beforeAnyPathTheCatalogIsAsked() {
        var g = NetworkGate()
        #expect(g.mayAsk() && !g.skipped)
    }

    @Test func withNoNetworkAnAskIsSkippedAndNoted() {
        var g = NetworkGate()
        #expect(!g.path(satisfied: false))
        #expect(!g.mayAsk() && g.skipped)
    }

    @Test func theNetworkBackAfterASkipReadsAgainOnce() {
        var g = NetworkGate()
        _ = g.path(satisfied: false)
        _ = g.mayAsk()
        #expect(!g.path(satisfied: false))  // still none
        #expect(g.path(satisfied: true) && !g.skipped)
        #expect(!g.path(satisfied: true))  // the same path again: nothing
        #expect(g.mayAsk())
    }

    @Test func theNetworkBackWithNoSkipReadsNothing() {
        var g = NetworkGate()
        _ = g.path(satisfied: true)
        _ = g.path(satisfied: false)
        #expect(!g.path(satisfied: true))
    }
}
