import Testing
@testable import ClasifyCore

/// CLA-367: no catalog asks with no network; the lists read again when it comes back.
/// (`#expect` cannot call a mutating method: each answer goes in a constant first.)
@Suite struct NetworkGateTests {
    @Test func beforeAnyPathTheCatalogIsAsked() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) beforeAnyPathTheCatalogIsAsked") }

        var g = NetworkGate()
        let asks = g.mayAsk()
        #expect(asks && !g.skipped)
    }

    @Test func withNoNetworkAnAskIsSkippedAndNoted() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withNoNetworkAnAskIsSkippedAndNoted") }

        var g = NetworkGate()
        let back = g.path(satisfied: false)
        let asks = g.mayAsk()
        #expect(!back && !asks && g.skipped)
    }

    @Test func theNetworkBackAfterASkipReadsAgainOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNetworkBackAfterASkipReadsAgainOnce") }

        var g = NetworkGate()
        _ = g.path(satisfied: false)
        _ = g.mayAsk()
        let still = g.path(satisfied: false)  // still none
        let back = g.path(satisfied: true)
        let again = g.path(satisfied: true)  // the same path again: nothing
        let asks = g.mayAsk()
        #expect(!still && back && !again && asks && !g.skipped)
    }

    @Test func theNetworkBackWithNoSkipReadsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNetworkBackWithNoSkipReadsNothing") }

        var g = NetworkGate()
        _ = g.path(satisfied: true)
        _ = g.path(satisfied: false)
        let back = g.path(satisfied: true)
        #expect(!back)
    }
}
