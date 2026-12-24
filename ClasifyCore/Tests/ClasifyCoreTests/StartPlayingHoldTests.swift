import Testing
@testable import ClasifyCore

/// CLA-355: after `play()` returned, a "paused" status reports "playing" until the status first
/// says playing, at most `StartPlayingHold.limit` (3 s). Anything else ends the hold at once.
@Suite struct StartPlayingHoldTests {
    let hold = StartPlayingHold(load: 1, at: 100)

    func check(_ status: StartPlayingHold.Status, load: Int = 1, wantsPlay: Bool = true, stopped: Bool = false,
               at: Double) -> StartPlayingHold.Verdict {
        hold.check(status, load: load, wantsPlay: wantsPlay, stopped: stopped, at: at)
    }

    /// Build 114, 23:28:09.85 to 23:28:11.35: paused for 1.5 s after `play()` ok.
    @Test func aPausedStatusInsideTheHoldReportsPlaying() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPausedStatusInsideTheHoldReportsPlaying") }

        #expect(check(.paused, at: 100.5) == .reportPlaying)
        #expect(check(.paused, at: 101.5) == .reportPlaying)
        #expect(check(.paused, at: 102.9) == .reportPlaying)
    }

    /// The engine drops the hold on `.over`, so a later "paused" reports at once.
    @Test func thePlayingStatusEndsTheHold() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlayingStatusEndsTheHold") }

        #expect(check(.playing, at: 100.5) == .over)
    }

    @Test func theCapReportsPausedAndMarksTheLog() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCapReportsPausedAndMarksTheLog") }

        #expect(check(.paused, at: 103) == .timedOut(ms: 3000))
        #expect(check(.paused, at: 104.25) == .timedOut(ms: 4250))
    }

    @Test func ourOwnPauseANewLoadAndAStopEndItAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) ourOwnPauseANewLoadAndAStopEndItAtOnce") }

        #expect(check(.paused, wantsPlay: false, at: 100.5) == .over)
        #expect(check(.paused, load: 2, at: 100.5) == .over)
        #expect(check(.paused, stopped: true, at: 100.5) == .over)
    }

    /// A phone call during a start (interrupted) or a stopped queue shows at once, as today.
    @Test func anotherStatusEndsItAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anotherStatusEndsItAtOnce") }

        #expect(check(.other, at: 100.5) == .over)
    }
}
