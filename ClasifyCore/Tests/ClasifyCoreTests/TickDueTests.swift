import Testing
@testable import ClasifyCore

/// CLA-202: `tickDue(at:)`, the timer rules that both shells' timer loops use.
@Suite struct TickDueTests {
    @Test func noTimerMeansNoTick() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noTimerMeansNoTick") }

        #expect(!AppState().tickDue(at: 100))
    }

    /// The toast, overlay, scroll bar, cover and letter timers end only after their time.
    @Test func aScreenTimerIsDueAfterItsEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aScreenTimerIsDueAfterItsEnd") }

        let timers: [WritableKeyPath<AppState, Double>] = [\.toastUntil, \.overlayUntil, \.scrollUntil, \.artUntil, \.letterUntil]
        for timer in timers {
            var s = AppState()
            s[keyPath: timer] = 100
            #expect(!s.tickDue(at: 99))
            #expect(!s.tickDue(at: 100))
            #expect(s.tickDue(at: 100.25))
        }
    }

    /// The "You’re in" beat and the playlist names' hold end at their time.
    @Test func aBeatIsDueAtItsEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBeatIsDueAtItsEnd") }

        let timers: [WritableKeyPath<AppState, Double>] = [\.beatUntil, \.namesHold]
        for timer in timers {
            var s = AppState()
            s[keyPath: timer] = 100
            #expect(!s.tickDue(at: 99.75))
            #expect(s.tickDue(at: 100))
        }
    }

    /// A song's read with no answer in 3 s.
    @Test func aLateReadIsDue() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLateReadIsDue") }

        var s = AppState()
        s.readsPending["song"] = 100
        #expect(!s.tickDue(at: 100 + readWait - 0.25))
        #expect(s.tickDue(at: 100 + readWait))
    }

    /// A play press that brought no music in 20 s.
    @Test func aSilentPlayIsDue() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSilentPlayIsDue") }

        var s = AppState()
        s.firstStepsBox.value.silentAt = 120
        #expect(!s.tickDue(at: 119))
        #expect(s.tickDue(at: 120))
    }

    /// A hint's tip shows after `hintTipAfter`.
    @Test func aHintIsDueWhenItsTipShows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aHintIsDueWhenItsTipShows") }

        var s = AppState()
        s.hint = .menu
        s.hintAt = 100
        #expect(!s.tickDue(at: 100 + AppState.hintTipAfter - 0.25))
        #expect(s.tickDue(at: 100 + AppState.hintTipAfter))
    }

    /// A beta's warning or end.
    @Test func aBetaIsDueAtItsWarningOrEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBetaIsDueAtItsWarningOrEnd") }

        var s = AppState()
        s.beta = BetaBuild(signed: 1000)
        #expect(s.betaDue > 1000)
        #expect(!s.tickDue(at: s.betaDue - 1))
        #expect(s.tickDue(at: s.betaDue))
    }

    /// The Activate screen's 1.5 s beat after "Welcome to the beta".
    @Test func theActivateBeatIsDue() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theActivateBeatIsDue") }

        var s = AppState()
        s.stack = [Frame(screen: .activate)]
        s.activatedAt = 100
        #expect(!s.tickDue(at: 100 + activateBeat - 0.25))
        #expect(s.tickDue(at: 100 + activateBeat))
    }

    /// Search's index, made again `Search.rebuildWait` after library data arrived.
    @Test func aStaleSearchIndexIsDue() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStaleSearchIndexIsDue") }

        var s = AppState()
        s.searchIndex = Search.Index(s)
        s.searchBox.value.stale = true
        s.searchBox.value.builtAt = 100
        #expect(!s.tickDue(at: 100 + Search.rebuildWait - 0.25))
        #expect(s.tickDue(at: 100 + Search.rebuildWait))
    }
}
