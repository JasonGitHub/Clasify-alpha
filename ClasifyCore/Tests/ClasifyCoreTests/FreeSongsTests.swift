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
    func expectWall(_ s: AppState, _ fx: [Effect], sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(s.stack == [Frame(screen: .pay)], sourceLocation: sourceLocation)
        #expect(s.current == nil && !s.isPlaying && fx.contains(.stop), sourceLocation: sourceLocation)
        #expect(!fx.contains { if case .load = $0 { true } else { false } }, sourceLocation: sourceLocation)
    }

    @Test func aSongCountsAfter30SecondsOnce() {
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
        var s = free()
        send(&s, .position(31, generation: s.playGen))
        #expect(s.freeSongs == ["f0"])
    }

    /// No wall while the third song plays: it plays to its end.
    @Test func theThirdSongPlaysOn() {
        var s = free(["f5", "f6"])
        let fx = send(&s, .position(30, generation: s.playGen), .position(31, generation: s.playGen), .play, .play)
        #expect(s.freeSongs == ["f5", "f6", "f0"] && s.payGated)
        #expect(s.top.screen == .now && s.isPlaying && fx == [.pause, .resume])
    }

    @Test func theWallComesWhenTheLastSongEnds() {
        var s = lastSong()
        let fx = send(&s, .trackEnded(generation: s.playGen))
        expectWall(s, fx)
    }

    @Test func theWallComesWhenAnotherSongComes() {
        var s = lastSong()
        #expect(send(&s, .trackChanged("f0", playing: true, generation: s.playGen)).isEmpty)  // the same song
        #expect(s.top.screen == .now)
        let fx = send(&s, .trackChanged("f1", playing: true, generation: s.playGen))
        expectWall(s, fx)
    }

    @Test func theWallComesOnNextAndPrev() {
        for (action, t) in [(Action.next, 0.0), (.prev, 1), (.prev, 20)] {  // Prev at 20 s: a restart, as a loop
            var s = lastSong()
            s.t = t
            let fx = send(&s, action)
            expectWall(s, fx)
        }
    }

    @Test func theWallComesOnANewPick() {
        var s = lastSong()
        send(&s, .menu)  // back to Focus
        let fx = send(&s, .wheel(2), .select)
        expectWall(s, fx)
    }

    /// Repeat One: the last song goes back to its start.
    @Test func theWallComesWhenTheLastSongLoops() {
        var s = lastSong()
        s.repeatMode = .one
        #expect(send(&s, .position(29, generation: s.playGen)).isEmpty)
        let fx = send(&s, .position(1, generation: s.playGen))
        expectWall(s, fx)
    }

    /// Repeat One: a seek to the last second, then the wrap to the start, is a loop.
    @Test func aWrapAfterASeekToTheEndIsALoop() {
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
        var s = lastSong()
        s.repeatMode = .one
        s.current?.track = "spotify:track:unknown"
        s.freeSongs[2] = "spotify:track:unknown"
        send(&s, .position(180, generation: s.playGen))
        #expect(s.top.screen == .now)
        let fx = send(&s, .position(0.5, generation: s.playGen))
        expectWall(s, fx)
    }

    /// A seek back to the start is no loop.
    @Test func aSeekBackIsNoLoop() {
        var s = lastSong()
        s.t = 28  // near the end, then a seek to the start
        s.seekAt = 100; s.seekTarget = 1; s.seekGen = s.playGen; s.seekTrack = "f0"
        send(&s, .position(1, generation: s.playGen))
        #expect(s.top.screen == .now && s.isPlaying)
    }

    @Test func aBetaBuildNeverCounts() {
        var s = free()
        s.beta = BetaBuild(signed: 1000, number: 600)
        send(&s, .position(40, generation: s.playGen))
        #expect(s.freeSongs.isEmpty && !s.freeCounts)
        s.freeSongs = ["a", "b", "c"]
        send(&s, .trackEnded(generation: s.playGen))
        #expect(s.top.screen == .now)
    }

    @Test func anActivatedMacNeverCounts() {
        var s = free()
        s.activated = true
        send(&s, .position(40, generation: s.playGen))
        #expect(s.freeSongs.isEmpty)
        s.freeSongs = ["a", "b", "c"]
        send(&s, .next)
        #expect(s.top.screen == .now && !s.payGated)
    }

    /// At launch, with the free songs used up: only the pay screen, also with no login. Nothing
    /// is restored, read or played behind it.
    @Test func aLaunchWithTheSongsUsedUpShowsThePayScreen() {
        var s = afterSetup()
        s.activated = false
        s.freeSongs = ["a", "b", "c"]
        send(&s, .betaBuild(launch), .spotifyAppFound(true))
        #expect(send(&s, .launch) == [.showWindow])  // no restore
        #expect(s.stack == [Frame(screen: .pay)] && !s.restoring)
        var fx = send(&s, .play, .next, .prev, .select, .menu, .wheel(1), .activated)
        fx += send(&s, .adopted(track: "t1", playlist: nil, playing: true, position: 0, generation: s.playGen))
        #expect(fx.isEmpty && s.stack == [Frame(screen: .pay)] && s.current == nil)
    }

    /// A launch build has no Activate step: with songs left, the launch goes on as before.
    @Test func aLaunchWithSongsLeftOpensTheMainMenu() {
        var s = afterSetup()
        s.activated = false
        s.freeSongs = ["a", "b"]
        send(&s, .betaBuild(launch), .spotifyAppFound(true))
        send(&s, .launch)
        #expect(s.stack == [Frame(screen: .main)] && s.restoring && !s.activateGated)
    }

    /// The status check at launch sets `activated` first. An unlock on the pay screen goes on
    /// to the main menu and restores the login. The counted songs stay.
    @Test func anUnlockLeavesThePayScreen() {
        var s = afterSetup()
        s.activated = false
        s.freeSongs = ["a", "b", "c"]
        send(&s, .betaBuild(launch), .spotifyAppFound(true), .launch)
        let fx = send(&s, .activation(.active(), request: nil))
        #expect(s.activated && s.stack == [Frame(screen: .main)] && s.restoring)
        #expect(fx.contains { if case .restoreSession = $0 { true } else { false } })
        #expect(s.freeSongs == ["a", "b", "c"] && !s.payGated)
    }

    /// No connection at launch: a remembered Mac stays unlocked; one never activated counts.
    @Test func offlineAtLaunchKeepsTheRememberedState() {
        var s = free(["a", "b", "c"])
        s.activated = true
        send(&s, .activation(.offline, request: nil), .next)
        #expect(s.activated && s.top.screen == .now)
        s = free()
        send(&s, .activation(.offline, request: nil), .position(30, generation: s.playGen))
        #expect(s.freeSongs == ["f0"])
    }

    /// A paid Mac that the launch check finds locked (a refund) gets the pay screen, not Activate.
    @Test func aLockedPaidMacGetsThePayScreen() {
        var s = free()
        s.activated = true
        let fx = send(&s, .activation(.locked, request: nil))
        #expect(s.stack == [Frame(screen: .pay)] && !s.activated && fx.contains(.stop) && fx.contains(.showWindow))
    }

    @Test func theCountIsSaved() {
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
