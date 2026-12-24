import Testing
@testable import ClasifyCore

/// CLA-353 (Jason "ok", 12-16): on the iPhone, while a song is starting, a Play press does not
/// pause; the start goes on and the music comes. "Starting" lasts from the Play (or the pick)
/// until the song's time first moves, at most `AppState.startHold` (8 s). The Mac is unchanged.
@Suite struct PlayDuringStartTests {
    /// Focus on the phone, with the song list open (nothing plays yet).
    func phoneFocus() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        send(&s, openFocus(1))
        return s
    }

    /// A pick of Focus track `i` at `now`: the load is on its way.
    func phonePick(_ i: Int = 0, now: Double = 100) -> AppState {
        var s = phoneFocus()
        send(&s, .wheel(i), .select, now: now)
        return s
    }

    /// The last run's song is on screen, paused at 0:20, on the phone.
    func phoneRestored() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        s.resumeWaiting = ResumeSpot(service: .spotify, list: "focus", track: "f2", t: 20)
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        return s
    }

    func paused(_ fx: [Effect]) -> Bool { fx.contains(.pause) }

    @Test func aPressDuringAPicksStartDoesNotPause() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPressDuringAPicksStartDoesNotPause") }

        var s = phonePick()
        #expect(s.isPlaying && s.loadPending)
        for press in [Action.play, .play, .transport(.playPause)] {
            #expect(!paused(send(&s, press, now: 101)))
            #expect(s.isPlaying && s.loadPending)
        }
    }

    @Test func aPressDuringTheRestoredSongsStartDoesNotPause() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPressDuringTheRestoredSongsStartDoesNotPause") }

        var s = phoneRestored()
        let start = send(&s, .transport(.playPause), now: 100)
        #expect(start.contains(.loadAt(trackID: "f2", context: "focus", at: 20, generation: s.playGen)))
        #expect(!paused(send(&s, .transport(.playPause), now: 101.3)))
        #expect(!paused(send(&s, .play, now: 102)))
        #expect(s.isPlaying && s.loadPending)
    }

    /// CTO point 3: Play before the last run's song is found (`.resumeRead`), Play again, then
    /// the song is found and starts: a press during that start does not pause.
    @Test func anEarlyPlayThenAPressDuringTheStartDoesNotPause() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEarlyPlayThenAPressDuringTheStartDoesNotPause") }

        var s = mainMenu()
        s.platform = .phone
        s.resumeWaiting = ResumeSpot(service: .spotify, list: "focus", track: "f2", t: 20)
        send(&s, .tick, now: 100)  // the song is read
        send(&s, .play, now: 100.2)  // early: it plays once found
        #expect(!paused(send(&s, .play, now: 100.5)))
        let found = send(&s, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks), now: 101)
        #expect(found.contains(.loadAt(trackID: "f2", context: "focus", at: 20, generation: s.playGen)))
        #expect(!paused(send(&s, .play, now: 101.5)))
        #expect(s.isPlaying && s.loadPending)
    }

    /// CTO point 1: the engine reports the start before the sound comes. A press then still
    /// does not pause; once the song's time moved, a press pauses.
    @Test func startingLastsUntilTheTimeMoves() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) startingLastsUntilTheTimeMoves") }

        var s = phonePick()
        let gen = s.playGen
        send(&s, .trackChanged("f0", playing: true, generation: gen), now: 102)
        #expect(!s.loadPending)
        #expect(!paused(send(&s, .play, now: 102.2)) && s.isPlaying)
        send(&s, .position(0, generation: gen), now: 102.5)  // not moved yet
        #expect(!paused(send(&s, .play, now: 102.6)) && s.isPlaying)
        send(&s, .position(0.4, generation: gen), now: 103)  // moved
        #expect(paused(send(&s, .play, now: 103.1)) && !s.isPlaying)
    }

    @Test func theRestoredSongIsStartingUntilItsTimeMovesPastItsPlace() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRestoredSongIsStartingUntilItsTimeMovesPastItsPlace") }

        var s = phoneRestored()
        send(&s, .transport(.playPause), now: 100)
        let gen = s.playGen
        send(&s, .trackChanged("f2", playing: true, generation: gen), .position(20, generation: gen), now: 102)
        #expect(!paused(send(&s, .transport(.playPause), now: 102.1)))
        send(&s, .position(20.5, generation: gen), now: 102.6)
        #expect(paused(send(&s, .transport(.playPause), now: 102.7)) && !s.isPlaying)
    }

    /// A start that never reports stops holding Play after `startHold`: a press pauses again.
    @Test func aStartOlderThanEightSecondsPausesAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStartOlderThanEightSecondsPausesAgain") }

        var s = phonePick(now: 100)
        #expect(!paused(send(&s, .play, now: 107.9)))
        #expect(paused(send(&s, .play, now: 108.1)) && !s.isPlaying)
    }

    /// The Mac keeps today's behavior: a press during the start pauses.
    @Test func theMacStillPausesDuringAStart() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacStillPausesDuringAStart") }

        var s = mainMenu()
        send(&s, openFocus(1))
        send(&s, .select, now: 100)
        #expect(s.isPlaying && s.loadPending)
        #expect(paused(send(&s, .play, now: 101)) && !s.isPlaying)
    }

    /// A failed load of the restored song: Play loads it again, as before.
    @Test func afterAFailedLoadPlayLoadsAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterAFailedLoadPlayLoadsAgain") }

        var s = phoneRestored()
        send(&s, .transport(.playPause), now: 100)
        send(&s, .loadFailed("That song can’t play here", generation: s.playGen), now: 101)
        #expect(!s.isPlaying)
        let fx = send(&s, .transport(.playPause), now: 101.5)
        #expect(fx.contains(.loadAt(trackID: "f2", context: "focus", at: 20, generation: s.playGen)))
    }

    /// A failed pick shows the song from before it, playing: a press pauses that song at once.
    @Test func afterAFailedPickTheOldSongPausesAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterAFailedPickTheOldSongPausesAtOnce") }

        var s = phonePick(0, now: 90)
        let gen = s.playGen
        send(&s, .trackChanged("f0", playing: true, generation: gen), .position(5, generation: gen), now: 92)
        send(&s, .wheel(1), .menu, .wheel(1), .select, now: 100)  // back to the list, the next song
        #expect(s.loadPending && s.current?.track == "f1")
        send(&s, .loadFailed("That song can’t play here", generation: s.playGen), now: 101)
        #expect(s.current?.track == "f0" && s.isPlaying)
        #expect(paused(send(&s, .play, now: 101.5)) && !s.isPlaying)
    }

    /// After the start, Pause and Play work as before.
    @Test func aPressAfterAPauseStillResumes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPressAfterAPauseStillResumes") }

        var s = phonePick()
        let gen = s.playGen
        send(&s, .trackChanged("f0", playing: true, generation: gen), .position(1, generation: gen), now: 102)
        #expect(paused(send(&s, .play, now: 103)))
        #expect(send(&s, .play, now: 103.5).contains(.resume) && s.isPlaying)
    }
}

/// CLA-355: the engine no longer reports the short "paused" after `play()`, so the reducer sees
/// two "playing" reports. Play presses stay ignored until the time moves, then pause.
@Suite struct PlayDuringStartPausedReportTests {
    @Test func twoPlayingReportsKeepTheMarkAndTheHold() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) twoPlayingReportsKeepTheMarkAndTheHold") }

        var s = mainMenu()
        s.platform = .phone
        send(&s, openFocus(1))
        send(&s, .select, now: 100)
        let gen = s.playGen
        send(&s, .trackChanged("f0", playing: true, generation: gen), now: 101)
        #expect(!send(&s, .play, now: 101.2).contains(.pause) && s.isPlaying)
        send(&s, .trackChanged("f0", playing: true, generation: gen), now: 102)  // a poll: no change
        #expect(s.isPlaying)
        #expect(!send(&s, .play, now: 102.2).contains(.pause) && s.isPlaying)
        send(&s, .position(0.5, generation: gen), now: 102.5)
        #expect(send(&s, .play, now: 102.6).contains(.pause) && !s.isPlaying)
    }
}
