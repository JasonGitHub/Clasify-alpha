import Testing
@testable import ClasifyCore

/// CLA-312 (log only): the lines around a lock card update, to see whether an update sent while
/// the app is in the background lands (build 109: 3 of 3 song changes in the background had no
/// "took" line, while updates after a press did).
@Suite struct LockCardLogTests {
    @Test func reasonNamesEachChangeInAFixedOrder() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) reasonNamesEachChangeInAFixedOrder") }

        #expect(LockCardLog.reason(song: true, play: false, cover: false, look: false, time: false) == "song")
        #expect(LockCardLog.reason(song: true, play: true, cover: true, look: true, time: true) == "song+play+cover+look+time")
        #expect(LockCardLog.reason(song: false, play: true, cover: false, look: false, time: true) == "play+time")
        #expect(LockCardLog.reason(song: false, play: false, cover: false, look: false, time: false) == "none")
    }

    /// iOS gives `backgroundTimeRemaining` as the largest Double while the app is in front.
    @Test func backgroundTimeIsRoundedSecondsOrMax() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) backgroundTimeIsRoundedSecondsOrMax") }

        #expect(LockCardLog.backgroundTime(24.6) == "25 s")
        #expect(LockCardLog.backgroundTime(0) == "0 s")
        #expect(LockCardLog.backgroundTime(.greatestFiniteMagnitude) == "max")
        #expect(LockCardLog.backgroundTime(.infinity) == "max")
        #expect(LockCardLog.backgroundTime(.nan) == "max")
    }

    @Test func startLineHasReasonPressBackgroundTimeAndTask() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) startLineHasReasonPressBackgroundTimeAndTask") }

        #expect(LockCardLog.start(reason: "song", pressMs: nil, backgroundTime: "25 s")
            == "lock card update start: reason song, no press yet, background time 25 s, background task none")
        #expect(LockCardLog.start(reason: "play", pressMs: 180, backgroundTime: "max")
            == "lock card update start: reason play, last press 180 ms ago, background time max, background task none")
    }

    @Test func returnedLineHasTimeSongAndState() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) returnedLineHasTimeSongAndState") }

        #expect(LockCardLog.returned(ms: 12, song: "5 of 26", state: "active")
            == "lock card update returned in 12 ms, content now 5 of 26, state active")
    }
}
