import Testing
@testable import ClasifyCore

/// CLA-323 (Jason "ok" 17:12 JST 12-24): an Apple Music song that fails to start after its new
/// queue was set leaves nothing playing, so the song from before it shows PAUSED, not playing.
/// A failure before the queue was set leaves the old song playing, as built. Play after the
/// failure retries the failed song (library sync fix B, as built). iPhone and Mac alike.
@Suite struct LoadFailStoppedTests {
    static let message = "That song can’t play here"
    static let old = TrackRef(playlist: "focus", track: "f2")
    static let picked = TrackRef(playlist: "focus", track: "f5")

    /// Apple Music plays Focus track 2 at 40 s; a pick of track 5 is loading.
    func loading(on platform: Platform) -> AppState {
        var s = playing(2)
        s.platform = platform
        s.service = .appleMusic
        send(&s, .position(40, generation: 1))
        send(&s, .menu, .wheel(3), .select)  // Focus track 5
        #expect(s.current == Self.picked && s.isPlaying && s.beforeLoad != nil)
        return s
    }

    /// The load failed after its queue was set: the old song is stopped.
    func failedStopped(on platform: Platform) -> AppState {
        var s = loading(on: platform)
        send(&s, .loadFailed(Self.message, generation: s.playGen, stopped: true))
        return s
    }

    @Test(arguments: [Platform.phone, .mac])
    func aFailAfterTheQueueWasSetShowsTheOldSongPaused(on platform: Platform) {
        var s = loading(on: platform)
        let depth = s.stack.count
        #expect(send(&s, .loadFailed(Self.message, generation: s.playGen, stopped: true)) == [])
        #expect(s.current == Self.old && s.t == 40 && !s.isPlaying)
        #expect(s.toast == Self.message)  // the toast text is unchanged
        #expect(s.top.screen == .now && s.stack.count == depth)
        #expect(s.failedPick == Self.picked && s.beforeLoad == nil && !s.loadPending && s.startAskedAt == nil)
    }

    @Test(arguments: [Platform.phone, .mac])
    func aFailBeforeTheQueueWasSetKeepsTheOldSongPlaying(on platform: Platform) {
        var s = loading(on: platform)
        send(&s, .loadFailed(Self.message, generation: s.playGen, stopped: false))
        #expect(s.current == Self.old && s.t == 40 && s.isPlaying)  // the old queue really plays on
        #expect(s.toast == Self.message && s.failedPick == Self.picked)
        s = loading(on: platform)
        send(&s, .loadFailed(Self.message, generation: s.playGen))  // the default is "not stopped"
        #expect(s.isPlaying)
    }

    @Test func aSongThatWasPausedBeforeStaysPaused() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongThatWasPausedBeforeStaysPaused") }

        var s = playing(2)
        s.service = .appleMusic
        send(&s, .position(40, generation: 1), .play, .menu, .wheel(3), .select)
        send(&s, .loadFailed(Self.message, generation: s.playGen, stopped: true))
        #expect(s.current == Self.old && s.t == 40 && !s.isPlaying && s.failedPick == Self.picked)
    }

    @Test func spotifyNeverSaysStopped() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) spotifyNeverSaysStopped") }

        #expect(Action.loadFailed("x", generation: 1) == .loadFailed("x", generation: 1, stopped: false))
        var s = playing(2)  // Spotify: what played before shows again, playing, as built
        send(&s, .position(40, generation: 1), .menu, .wheel(3), .select)
        send(&s, .loadFailed(Self.message, generation: s.playGen))
        #expect(s.current == Self.old && s.isPlaying && s.failedPick == nil)
        #expect(send(&s, .play) == [.pause])
    }

    @Test(arguments: [Platform.phone, .mac])
    func playAfterTheFailRetriesTheFailedSongWithAFreshLoad(on platform: Platform) {
        var s = failedStopped(on: platform)
        let gen = s.playGen
        // Never `.resume` (that would play the dead queue): a new load of the failed song, with its list.
        #expect(send(&s, .play) == [.load(trackID: "f5", context: "focus", autoplay: true, generation: gen + 1)])
        #expect(s.current == Self.picked && s.isPlaying && s.failedPick == nil)
        #expect(s.beforeLoad == BeforeLoad(current: Self.old, t: 40, isPlaying: false))
        // The lock card's ⏯ does the same.
        s = failedStopped(on: platform)
        #expect(send(&s, .transport(.playPause)) == [.load(trackID: "f5", context: "focus", autoplay: true, generation: gen + 1)])
    }

    @Test(arguments: [Platform.phone, .mac])
    func nextPrevAndSeeksAfterTheFailLeaveTheDeadQueueAlone(on platform: Platform) {
        var s = failedStopped(on: platform)
        let gen = s.playGen
        // Nothing is loaded: no skip or seek goes to the player, and Play still retries.
        for key in [Action.next, .prev, .transport(.next), .transport(.prev)] {
            #expect(send(&s, key) == [])
            #expect(s.current == Self.old && s.t == 40 && !s.isPlaying && s.failedPick == Self.picked && s.playGen == gen)
        }
        send(&s, .select)  // the scrub bar: the place moves on screen only (clamped to the 30 s song)
        #expect(s.nowMode == .scrub)
        #expect(!send(&s, .wheel(1)).contains { if case .seek = $0 { true } else { false } })
        #expect(s.t == 29 && s.failedPick == Self.picked && s.playGen == gen)
        #expect(send(&s, .play).contains(.load(trackID: "f5", context: "focus", autoplay: true, generation: gen + 1)))
    }

    @Test(arguments: [Platform.phone, .mac])
    func aNewPickAfterTheFailLoadsNormally(on platform: Platform) {
        var s = failedStopped(on: platform)
        let gen = s.playGen
        #expect(send(&s, .menu, .wheel(-2), .select).contains(.load(trackID: "f3", context: "focus", autoplay: true, generation: gen + 1)))
        #expect(s.current == TrackRef(playlist: "focus", track: "f3") && s.isPlaying && s.failedPick == nil)
        send(&s, .trackChanged("f3", playing: true, generation: s.playGen))
        #expect(!s.loadPending && s.beforeLoad == nil)
        #expect(send(&s, .next).contains(.next(generation: s.playGen)))  // skips work again
    }

    @Test(arguments: [Platform.phone, .mac])
    func theAppLeavingAndComingBackKeepsTheOldSongPaused(on platform: Platform) {
        var s = failedStopped(on: platform)
        let spot = ResumeSpot(service: .appleMusic, list: "focus", track: "f2", t: 40)
        #expect(s.resumeSpot == spot)
        // The app leaving the front writes the spot as it is: the old song at its place.
        #expect(ResumeSpot.write(before: spot, after: s.resumeSpot, written: nil, playing: s.isPlaying, now: true) == .spot(spot))
        let fx = send(&s, .appInactive, .appActive)
        #expect(!fx.contains { if case .load = $0 { true } else if case .resume = $0 { true } else { false } })
        #expect(s.current == Self.old && s.t == 40 && !s.isPlaying && s.failedPick == Self.picked)
    }

    @Test(arguments: [Platform.phone, .mac])
    func aSecondFailInARowShowsTheOldSongPausedAgain(on platform: Platform) {
        var s = failedStopped(on: platform)
        send(&s, .play)  // retries the failed song
        send(&s, .loadFailed(Self.message, generation: s.playGen, stopped: true))
        #expect(s.current == Self.old && s.t == 40 && !s.isPlaying)
        #expect(s.toast == Self.message && s.failedPick == Self.picked)
        // The retry fails before its queue: nothing played, so the old song stays paused.
        send(&s, .play)
        send(&s, .loadFailed(Self.message, generation: s.playGen, stopped: false))
        #expect(s.current == Self.old && s.t == 40 && !s.isPlaying && s.failedPick == Self.picked)
        // Codex on #1307: still nothing loaded, so skips still send nothing and Play still retries.
        #expect(s.oldSongUnloaded && send(&s, .next) == [] && send(&s, .prev) == [])
        #expect(s.failedPick == Self.picked)
        let gen = s.playGen
        #expect(send(&s, .play).contains(.load(trackID: "f5", context: "focus", autoplay: true, generation: gen + 1)))
    }

    @Test(arguments: [Platform.phone, .mac])
    func aLoadThatPlaysEndsTheUnloadedState(on platform: Platform) {
        var s = failedStopped(on: platform)
        send(&s, .menu, .wheel(-2), .select)  // Focus track 3 loads and plays
        send(&s, .trackChanged("f3", playing: true, generation: s.playGen))
        #expect(!s.failStopped)
        // Paused, a pick fails before its queue: the old queue is there, so skips go to it.
        send(&s, .position(5, generation: s.playGen), .play, .menu, .wheel(2), .select)
        send(&s, .loadFailed(Self.message, generation: s.playGen, stopped: false))
        #expect(s.current?.track == "f3" && !s.isPlaying && s.failedPick != nil && !s.oldSongUnloaded)
        #expect(send(&s, .next).contains { if case .next = $0 { true } else { false } })
    }

    @Test func onlyAQueueOfTheFailedLoadMeansTheOldSongStopped() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyAQueueOfTheFailedLoadMeansTheOldSongStopped") }

        #expect(LoadFailure.oldSongStopped(queueSetBy: 7, failed: 7))  // the prepare or play failed
        #expect(!LoadFailure.oldSongStopped(queueSetBy: 6, failed: 7))  // the read failed: load 6's queue plays on
        #expect(!LoadFailure.oldSongStopped(queueSetBy: nil, failed: 1))  // the first load: nothing played
    }
}
