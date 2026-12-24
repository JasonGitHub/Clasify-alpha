import Testing
@testable import ClasifyCore

/// Paid flow (Jason 01:08 JST 12-07): a launch build asks for no email. It counts played songs
/// itself, and after `freeSongLimit` songs the pay screen comes at the next song. A beta build
/// stays as it was.
@Suite struct FreeSongsTests {
    let launch = BetaBuild(signed: 1000, number: 600, launch: true)

    /// Playing Focus track 0 in a launch build on a Mac that is not activated, with the songs
    /// in `counted` already counted.
    func free(_ counted: [String] = []) -> AppState {
        var s = playing(0)
        s.beta = launch
        s.activated = false
        s.freeSongs = counted
        return s
    }

    /// Playing the last free song: two others and this one counted.
    func lastSong() -> AppState { free(["f5", "f6", "f0"]) }

    /// Call it with the state after the send: an argument is read before a later `&s` changes it.
    /// Spec D: the pay screen opens over the screen that shows; an empty Now Playing closes.
    func expectWall(_ s: AppState, _ fx: [Effect], resume: String? = "f0", sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(s.top.screen == .pay && s.payStep == .join && s.stack.count > 1, sourceLocation: sourceLocation)
        #expect(!s.stack.contains { $0.screen == .now }, sourceLocation: sourceLocation)
        if let resume { #expect(s.payResume == TrackRef(playlist: "focus", track: resume), sourceLocation: sourceLocation) }
        #expect(s.current == nil && !s.isPlaying && fx.contains(.stop), sourceLocation: sourceLocation)
        #expect(!fx.contains { if case .load = $0 { true } else { false } }, sourceLocation: sourceLocation)
    }

    @Test func aSongCountsAfter30SecondsOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongCountsAfter30SecondsOnce") }

        var s = free()
        send(&s, .position(29, generation: s.playGen))
        #expect(s.freeSongs.isEmpty)  // 29 s does not count
        send(&s, .position(30, generation: s.playGen), .position(31, generation: s.playGen))
        #expect(s.freeSongs == ["f0"])
        send(&s, .trackChanged("f1", playing: true, generation: s.playGen), .position(40, generation: s.playGen))
        send(&s, .trackChanged("f0", playing: true, generation: s.playGen), .position(35, generation: s.playGen))
        #expect(s.freeSongs == ["f0", "f1"])  // the same ID twice counts once
        #expect(s.top.screen == .now && s.isPlaying)
    }

    @Test func aSeekCountsAsPlay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSeekCountsAsPlay") }

        var s = free()
        send(&s, .position(31, generation: s.playGen))
        #expect(s.freeSongs == ["f0"])
    }

    /// No wall while the third song plays: it plays to its end.
    @Test func theThirdSongPlaysOn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theThirdSongPlaysOn") }

        var s = free(["f5", "f6"])
        let fx = send(&s, .position(30, generation: s.playGen), .position(31, generation: s.playGen), .play, .play)
        #expect(s.freeSongs == ["f5", "f6", "f0"] && s.payGated)
        #expect(s.top.screen == .now && s.isPlaying && fx == [.pause, .resume])
    }

    @Test func theWallComesWhenTheLastSongEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWallComesWhenTheLastSongEnds") }

        var s = lastSong()
        let fx = send(&s, .trackEnded(generation: s.playGen))
        expectWall(s, fx)
    }

    @Test func theWallComesWhenAnotherSongComes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWallComesWhenAnotherSongComes") }

        var s = lastSong()
        #expect(send(&s, .trackChanged("f0", playing: true, generation: s.playGen)).isEmpty)  // the same song
        #expect(s.top.screen == .now)
        let fx = send(&s, .trackChanged("f1", playing: true, generation: s.playGen))
        expectWall(s, fx, resume: "f1")  // the new song plays after the unlock
    }

    @Test func theWallComesOnNextAndPrev() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWallComesOnNextAndPrev") }

        for (action, t) in [(Action.next, 0.0), (.prev, 1), (.prev, 20)] {  // Prev at 20 s: a restart, as a loop
            var s = lastSong()
            s.t = t
            let fx = send(&s, action)
            expectWall(s, fx)
        }
    }

    @Test func theWallComesOnANewPick() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWallComesOnANewPick") }

        var s = lastSong()
        send(&s, .menu)  // back to Focus
        let fx = send(&s, .wheel(2), .select)
        expectWall(s, fx, resume: nil)
        #expect(s.payResume?.playlist == "focus" && s.stack.count == 4)  // over Focus
    }

    /// Repeat One: the last song goes back to its start.
    @Test func theWallComesWhenTheLastSongLoops() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWallComesWhenTheLastSongLoops") }

        var s = lastSong()
        s.repeatMode = .one
        #expect(send(&s, .position(29, generation: s.playGen)).isEmpty)
        let fx = send(&s, .position(1, generation: s.playGen))
        expectWall(s, fx)
    }

    /// Repeat One: a seek to the last second, then the wrap to the start, is a loop.
    @Test func aWrapAfterASeekToTheEndIsALoop() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aWrapAfterASeekToTheEndIsALoop") }

        var s = lastSong()
        s.repeatMode = .one
        s.t = 10
        s.seekAt = 100; s.seekTarget = 29; s.seekGen = s.playGen; s.seekTrack = "f0"
        send(&s, .position(29, generation: s.playGen))
        #expect(s.top.screen == .now)
        let fx = send(&s, .position(0.5, generation: s.playGen), now: 101)
        expectWall(s, fx)
    }

    /// A song with no known length: a jump back to the start is a loop too.
    @Test func aSongWithNoLengthLoops() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongWithNoLengthLoops") }

        var s = lastSong()
        s.repeatMode = .one
        s.current?.track = "spotify:track:unknown"
        s.freeSongs[2] = "spotify:track:unknown"
        send(&s, .position(180, generation: s.playGen))
        #expect(s.top.screen == .now)
        let fx = send(&s, .position(0.5, generation: s.playGen))
        expectWall(s, fx, resume: "spotify:track:unknown")
    }

    /// A seek back to the start is no loop.
    @Test func aSeekBackIsNoLoop() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSeekBackIsNoLoop") }

        var s = lastSong()
        s.t = 28  // near the end, then a seek to the start
        s.seekAt = 100; s.seekTarget = 1; s.seekGen = s.playGen; s.seekTrack = "f0"
        send(&s, .position(1, generation: s.playGen))
        #expect(s.top.screen == .now && s.isPlaying)
    }

    @Test func aBetaBuildNeverCounts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBetaBuildNeverCounts") }

        var s = free()
        s.beta = BetaBuild(signed: 1000, number: 600)
        send(&s, .position(40, generation: s.playGen))
        #expect(s.freeSongs.isEmpty && !s.freeCounts)
        s.freeSongs = ["a", "b", "c"]
        send(&s, .trackEnded(generation: s.playGen))
        #expect(s.top.screen == .now)
    }

    @Test func anActivatedMacNeverCounts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anActivatedMacNeverCounts") }

        var s = free()
        s.activated = true
        send(&s, .position(40, generation: s.playGen))
        #expect(s.freeSongs.isEmpty)
        s.freeSongs = ["a", "b", "c"]
        send(&s, .next)
        #expect(s.top.screen == .now && !s.payGated)
    }

    /// Spec D: a launch opens as before, also with the free songs used up. The pay screen
    /// comes only when a song is to start. A launch build has no Activate step.
    @Test func aLaunchOpensTheMainMenu() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLaunchOpensTheMainMenu") }

        for counted in [["a", "b"], ["a", "b", "c"]] {
            var s = afterSetup()
            s.activated = false
            s.freeSongs = counted
            send(&s, .betaBuild(launch), .spotifyAppFound(true))
            send(&s, .launch)
            #expect(s.stack == [Frame(screen: .main)] && s.restoring && !s.activateGated)
        }
    }

    /// No connection at launch: a remembered Mac stays unlocked; one never activated counts.
    @Test func offlineAtLaunchKeepsTheRememberedState() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offlineAtLaunchKeepsTheRememberedState") }

        var s = free(["a", "b", "c"])
        s.activated = true
        send(&s, .activation(.offline, request: nil), .next)
        #expect(s.activated && s.top.screen == .now)
        s = free()
        send(&s, .activation(.offline, request: nil), .position(30, generation: s.playGen))
        #expect(s.freeSongs == ["f0"])
    }

    /// A paid Mac that the launch check finds locked (a refund) has no free songs left: what
    /// plays stops at the pay screen, and so does every later start.
    @Test func aLockedPaidMacGetsThePayScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLockedPaidMacGetsThePayScreen") }

        var s = free(["a"])
        s.activated = true
        let fx = send(&s, .activation(.locked, request: nil))
        expectWall(s, fx)
        #expect(!s.activated && s.freeSongs.count == freeSongLimit && s.payGated)
        #expect(Settings(from: { let f = FakeSettings(); s.settings.save(to: f); return f }()).freeSongs.count == freeSongLimit)
    }

    @Test func theCountIsSaved() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCountIsSaved") }

        let store = FakeSettings()
        var saved = Settings()
        saved.freeSongs = ["spotify:track:1", "local:a,b", "3"]
        saved.save(to: store)
        #expect(store.values["free.songs"] == "spotify:track:1\nlocal:a,b\n3")
        #expect(Settings(from: store).freeSongs == saved.freeSongs)
        store.values["free.songs"] = "a\nb\nc\nd"
        #expect(Settings(from: store).freeSongs == ["a", "b", "c"])
    }
}
