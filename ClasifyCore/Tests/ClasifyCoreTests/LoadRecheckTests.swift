import Testing
@testable import ClasifyCore

/// CLA-204: which newest Spotify state the player handles again after a play.
@Suite struct LoadRecheckTests {
    func handles(_ moment: LoadRecheck.Moment, ours: Bool = true, after: Bool = true, taken: Bool = false, commands: Bool = false) -> Bool {
        LoadRecheck.handles(at: moment, onOurDevice: ours, cameAfterPlay: after, taken: taken, commandsAfterPlay: commands)
    }

    /// The frozen bar: a state of this Mac came after the play and was not taken.
    @Test func aStateOfThisLoadIsHandledAtOnceAndAtTheWindowEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStateOfThisLoadIsHandledAtOnceAndAtTheWindowEnd") }

        #expect(handles(.ack) && handles(.windowEnd))
    }

    /// The song from before the load must not show again.
    @Test func aStateFromBeforeThePlayIsNeverHandled() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStateFromBeforeThePlayIsNeverHandled") }

        #expect(!handles(.ack, after: false) && !handles(.windowEnd, after: false))
    }

    /// The window hides a short "no device" or "other device" state: no loss from a recheck.
    @Test func anotherDeviceOrNoneNeverEndsControl() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anotherDeviceOrNoneNeverEndsControl") }

        #expect(!handles(.ack, ours: false) && !handles(.windowEnd, ours: false))
    }

    /// A state that `handle` already took is not sent again with an old position.
    @Test func aTakenStateIsNotHandledAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTakenStateIsNotHandledAgain") }

        #expect(!handles(.ack, taken: true) && !handles(.windowEnd, taken: true))
    }

    /// A pause, skip or seek after the play: the newest state can be from before it.
    @Test func commandsAfterThePlayWaitForTheWindowEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) commandsAfterThePlayWaitForTheWindowEnd") }

        #expect(!handles(.ack, commands: true) && handles(.windowEnd, commands: true))
    }
}

extension LoadRecheckTests {
    /// What the reducer does with the state that the window end handles: a relinked track URI
    /// shows by its ID with the picked song's words until its read answers, and the bar moves.
    @Test func aRelinkedTrackAfterTheWindowShowsAndTheBarMoves() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRelinkedTrackAfterTheWindowShowsAndTheBarMoves") }

        var s = playing()
        let picked = s.track(s.current!)!
        #expect(s.isPlaying && s.t == 0 && s.loadPending)
        let relinked = "spotify:track:relinked"
        let fx = send(&s, .trackChanged(relinked, playing: true, generation: s.playGen))
        #expect(s.current?.track == relinked && s.isPlaying && !s.loadPending)
        #expect(s.waitingWords(s.current!) == NowWords(title: picked.title, artist: picked.artist))
        #expect(fx == [.readTrack(relinked)])
        send(&s, .position(12, generation: s.playGen))
        #expect(s.t == 12)
    }
}
