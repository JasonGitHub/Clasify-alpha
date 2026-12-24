import Testing
@testable import ClasifyCore

/// CLA-331 (Jason 13:25 JST 12-15): after a restart the last song shows paused, at its place,
/// and plays only on Play.
@Suite struct ResumeRestoreTests {
    let spot = ResumeSpot(service: .spotify, list: "focus", track: "f2", t: 20)  // Focus songs are 30 s long

    /// Signed in on the main menu, with the last run's spot waiting.
    func waiting() -> AppState {
        var s = mainMenu()
        s.resumeWaiting = spot
        return s
    }

    /// Effects that would start or move the engine.
    func moves(_ fx: [Effect]) -> [Effect] {
        fx.filter {
            switch $0 {
            case .load, .loadAt, .resume, .next, .prev, .seek: true
            default: false
            }
        }
    }

    @Test func theSavedSongShowsPausedAtItsPlaceOnceItsListIsRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSavedSongShowsPausedAtItsPlaceOnceItsListIsRead") }

        var s = waiting()
        let fx = send(&s, .tick)
        #expect(fx.contains(.readResumeSong(list: "focus", track: "f2")))
        #expect(s.current == nil)  // nothing shows before the read
        #expect(!send(&s, .tick).contains(.readResumeSong(list: "focus", track: "f2")))  // one read at a time
        let after = send(&s, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(s.current == TrackRef(playlist: "focus", track: "f2") && s.t == 20 && !s.isPlaying)
        #expect(s.resumePick == TrackRef(playlist: "focus", track: "f2") && s.resumeWaiting == nil)
        #expect(s.track(TrackRef(playlist: "focus", track: "f2"))?.title == "f2")  // its words show
        #expect(moves(after).isEmpty)
    }

    /// A place at or past the song's end (the list changed its length) starts the song at 0:00.
    @Test func aPlacePastTheSongsEndStartsAtZero() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlacePastTheSongsEndStartsAtZero") }

        var s = mainMenu()
        s.resumeWaiting = ResumeSpot(service: .spotify, list: "focus", track: "f2", t: 45)
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(s.current?.track == "f2" && s.t == 0)
    }

    /// CTO point d: a restored song never loads or plays without a Play input.
    @Test func aRestoredSongNeverLoadsWithoutPlay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRestoredSongNeverLoadsWithoutPlay") }

        var s = waiting()
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        var fx = send(&s, .tick, .wheel(1), .wheel(-1), .activated, .offline(false), .appInactive, .appActive, .next)
        fx += send(&s, .select)  // the top row: Now Playing
        fx += send(&s, .wheel(3), .menu, .tick)
        #expect(moves(fx).isEmpty)
        #expect(s.t == 20 && !s.isPlaying && s.resumePick != nil)
        // ⏮ goes back to the start of the song, with nothing sent.
        #expect(moves(send(&s, .prev)).isEmpty && s.t == 0 && s.resumePick != nil)
    }

    @Test func playLoadsTheRestoredSongWithItsListAtItsPlace() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playLoadsTheRestoredSongWithItsListAtItsPlace") }

        var s = waiting()
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        let gen = s.playGen
        let fx = send(&s, .transport(.playPause))
        // One load at the place (CLA-331 part C): no seek after it, so no sound from 0:00.
        #expect(moves(fx) == [.loadAt(trackID: "f2", context: "focus", at: 20, generation: gen + 1)])
        #expect(s.isPlaying && s.resumePick == nil && s.current == TrackRef(playlist: "focus", track: "f2"))
        // A second press pauses as for any song.
        #expect(send(&s, .transport(.playPause)).contains(.pause) && !s.isPlaying)
    }

    /// A song with no list of ours (a Spotify station) loads alone.
    @Test func aSongWithNoListLoadsAlone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongWithNoListLoadsAlone") }

        var s = mainMenu()
        s.service = .appleMusic  // Spotify plays no song with no list: such a spot is not kept
        s.resumeWaiting = ResumeSpot(service: .appleMusic, list: "", track: "spotify:track:x", t: 0)
        #expect(send(&s, .tick).contains(.readResumeSong(list: "", track: "spotify:track:x")))
        let song = Track(id: "spotify:track:x", title: "x", artist: "y", duration: 100)
        send(&s, .resumeRead(list: "", track: "spotify:track:x", tracks: [song]))
        let fx = send(&s, .transport(.playPause))
        #expect(moves(fx) == [.loadAt(trackID: "spotify:track:x", context: nil, at: nil, generation: s.playGen)])
    }

    @Test func aSongGoneFromItsListDropsTheSpot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongGoneFromItsListDropsTheSpot") }

        var s = waiting()
        send(&s, .tick)
        send(&s, .resumeRead(list: "focus", track: "f2", tracks: Array(focus.tracks.prefix(2))))
        #expect(s.current == nil && s.resumeWaiting == nil && s.resumePick == nil)
        #expect(!send(&s, .tick, .activated).contains(.readResumeSong(list: "focus", track: "f2")))
    }

    @Test func aFailedReadTriesAgainWhenTheNetworkComesBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedReadTriesAgainWhenTheNetworkComesBack") }

        var s = waiting()
        send(&s, .tick)
        send(&s, .resumeRead(list: "focus", track: "f2", tracks: nil))
        #expect(s.current == nil && s.resumeWaiting == spot)
        #expect(!send(&s, .tick).contains(.readResumeSong(list: "focus", track: "f2")))
        #expect(send(&s, .offline(false)).contains(.readResumeSong(list: "focus", track: "f2")))
        send(&s, .resumeRead(list: "focus", track: "f2", tracks: nil))
        #expect(send(&s, .activated).contains(.readResumeSong(list: "focus", track: "f2")))  // the app came to the front
    }

    @Test func itWaitsWhileOfflineAndBeforeTheSignIn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) itWaitsWhileOfflineAndBeforeTheSignIn") }

        var s = waiting()
        s.offline = true
        #expect(!send(&s, .tick).contains(.readResumeSong(list: "focus", track: "f2")))
        var out = afterSetup()  // the login screen: not signed in
        out.resumeWaiting = spot
        #expect(!send(&out, .tick).contains(.readResumeSong(list: "focus", track: "f2")) && out.resumeWaiting == spot)
    }

    /// A song on screen first (Spotify's own, or a pick) wins; so does another service.
    @Test func aSongOnScreenFirstOrAnotherServiceDropsTheSpot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongOnScreenFirstOrAnotherServiceDropsTheSpot") }

        var s = playing()
        s.resumeWaiting = spot
        #expect(!send(&s, .tick).contains(.readResumeSong(list: "focus", track: "f2")) && s.resumeWaiting == nil)
        var other = waiting()
        other.resumeWaiting = ResumeSpot(service: .appleMusic, list: "p", track: "i.1", t: 3)
        send(&other, .tick)
        #expect(other.resumeWaiting == nil)
        // A read that lands after a pick shows nothing.
        var late = waiting()
        send(&late, .tick)
        send(&late, openFocus(1))
        send(&late, .wheel(0), .select)  // plays Focus f0
        send(&late, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(late.current?.track == "f0" && late.resumePick == nil)
    }

    /// The Store takes the saved spot at launch when its service is the active one.
    @MainActor @Test func theStoreTakesTheSavedSpotOfTheActiveServiceOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreTakesTheSavedSpotOfTheActiveServiceOnly") }

        let saved = FakeSettings()
        ResumeSpot.save(spot, to: saved)
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: AppState(), env: Dependencies(now: { 0 }, random: { _ in 0 }), settings: saved)
        #expect(store.state.resumeWaiting == spot)
        ResumeSpot.save(ResumeSpot(service: .appleMusic, list: "p", track: "i.1", t: 3), to: saved)
        let other = Store(player: FakePlayer(), library: FakeLibrary(), state: AppState(), env: Dependencies(now: { 0 }, random: { _ in 0 }), settings: saved)
        #expect(other.state.resumeWaiting == nil)
    }

    /// CLA-331: an engine with no load at a place loads, then seeks (the default).
    @MainActor @Test func theDefaultLoadAtAPlaceLoadsThenSeeks() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theDefaultLoadAtAPlaceLoadsThenSeeks") }

        let player = FakePlayer()
        player.load(trackID: "a", context: "L", autoplay: true, at: 12, generation: 3)
        player.load(trackID: "b", context: nil, autoplay: true, at: nil, generation: 4)
        #expect(player.calls == ["load a L true", "seek 12.0", "load b - true"])
    }

    /// The Store sends `.loadAt` to the engine's load at a place.
    @MainActor @Test func theStoreSendsTheLoadAtItsPlace() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreSendsTheLoadAtItsPlace") }

        var s = waiting()
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        let player = FakePlayer()
        let store = Store(player: player, library: FakeLibrary(), state: s, env: Dependencies(now: { 100 }, random: { _ in 0 }))
        store.send(.transport(.playPause))
        #expect(player.calls.contains("load f2 focus true") && player.calls.contains("seek 20.0"))
    }

    /// The Play button (main menu or Now Playing) and the lock card's ⏯ take the same path.
    @Test func thePlayButtonAndTheLockCardKeyLoadTheRestoredSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlayButtonAndTheLockCardKeyLoadTheRestoredSong") }

        for press in [Action.play, .transport(.playPause)] {
            var s = waiting()
            send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
            let fx = send(&s, press)
            #expect(moves(fx) == [.loadAt(trackID: "f2", context: "focus", at: 20, generation: s.playGen)])
        }
    }

    /// After the load, the song is like any other: the engine's reports drive it, and the
    /// free-song count and the analytics come from its positions, as for a normal Play.
    @Test func afterItsLoadTheRestoredSongIsLikeAnyOther() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterItsLoadTheRestoredSongIsLikeAnyOther") }

        var s = waiting()
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks), .transport(.playPause))
        let gen = s.playGen
        send(&s, .trackChanged("f2", playing: true, generation: gen), .position(21, generation: gen))
        #expect(s.isPlaying && !s.loadPending && s.beforeLoad == nil && s.resumePick == nil && s.t == 21)
        #expect(send(&s, .next).contains(.next(generation: gen + 1)))  // Next goes to the engine now
    }

    /// CTO on #895: a load that fails keeps the song on screen, paused at its place, and Play
    /// tries it again (any service), as after a failed Apple Music pick.
    @Test func aFailedLoadKeepsTheSongAndPlayTriesAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedLoadKeepsTheSongAndPlayTriesAgain") }

        var s = waiting()
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks), .transport(.playPause))
        send(&s, .loadFailed("That song can’t play here", generation: s.playGen))
        #expect(s.current == TrackRef(playlist: "focus", track: "f2") && s.t == 20 && !s.isPlaying)
        #expect(s.resumePick == TrackRef(playlist: "focus", track: "f2") && s.failedPick == nil)
        #expect(s.toast == "That song can’t play here")
        let fx = send(&s, .transport(.playPause))
        #expect(moves(fx) == [.loadAt(trackID: "f2", context: "focus", at: 20, generation: s.playGen)])
    }

    /// CTO on #895: a spot whose song is gone is removed from the settings store, so it is not
    /// read again at each start.
    @MainActor @Test func theStoreRemovesASpotWhoseSongIsGone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreRemovesASpotWhoseSongIsGone") }

        let saved = FakeSettings()
        saved.values = ["setup.done": "true", "activate.done": "true"]  // the Store loads these over the state
        ResumeSpot.save(spot, to: saved)
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: mainMenu(), env: Dependencies(now: { 100 }, random: { _ in 0 }), settings: saved)
        store.send(.tick)
        #expect(store.state.resumeBox.value.reading && ResumeSpot(from: saved) == spot)
        store.send(.resumeRead(list: "focus", track: "f2", tracks: nil))  // a failed read: kept
        #expect(ResumeSpot(from: saved) == spot)
        store.send(.offline(false))
        store.send(.resumeRead(list: "focus", track: "f2", tracks: Array(focus.tracks.prefix(2))))  // gone
        #expect(store.state.resumeWaiting == nil && ResumeSpot(from: saved) == nil)
    }

    /// A saved spot of another service is removed at launch.
    @MainActor @Test func theStoreRemovesASpotOfAnotherService() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreRemovesASpotOfAnotherService") }

        let saved = FakeSettings()
        ResumeSpot.save(ResumeSpot(service: .appleMusic, list: "p", track: "i.1", t: 3), to: saved)
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: AppState(), env: Dependencies(now: { 0 }, random: { _ in 0 }), settings: saved)
        #expect(store.state.resumeWaiting == nil && ResumeSpot(from: saved) == nil)
    }

    /// Codex on #895: a read that answers after a sign-out (here a session that expired) shows
    /// nothing; the spot waits and is read again after the next sign-in.
    @Test func aReadFromBeforeASignOutShowsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReadFromBeforeASignOutShowsNothing") }

        var s = waiting()
        send(&s, .tick, .expire)
        send(&s, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(!s.signedIn && s.current == nil && s.resumePick == nil && s.resumeWaiting == spot)
        #expect(!s.resumeBox.value.reading)
    }

    /// Codex on #895: a song that Spotify already plays at launch takes the place of a restored
    /// song that was not loaded yet; the Now Playing row is already there, so the pick stays.
    @Test func aSongSpotifyPlaysAtLaunchReplacesTheUnloadedRestoredSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongSpotifyPlaysAtLaunchReplacesTheUnloadedRestoredSong") }

        var s = waiting()
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        let sel = s.stack[0].sel
        send(&s, .adopted(track: "x9", playlist: nil, playing: true, position: 30, generation: s.playGen))
        #expect(s.current == TrackRef(playlist: "", track: "x9") && s.isPlaying && s.t == 30)
        #expect(s.resumePick == nil && s.stack[0].sel == sel)
        #expect(moves(send(&s, .tick)).isEmpty)
    }

    /// Codex on #895: a row the person picked on the main menu before the read ends stays picked
    /// when the Now Playing row comes on top. An untouched menu stays on the top row (Q3).
    @Test func theRestoredRowKeepsThePickedMenuRow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRestoredRowKeepsThePickedMenuRow") }

        var s = waiting()
        send(&s, .tick, .wheel(1))
        let sel = s.stack[0].sel
        #expect(sel > 0)
        send(&s, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(s.stack[0].sel == sel + 1)
        var t = waiting()
        send(&t, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(t.stack[0].sel == 0)
    }

    /// Codex on #895: another song picked before Play that fails to load gives back the restored
    /// song as it was: paused, not loaded, so Play loads it at its place.
    @Test func aFailedOtherSongGivesBackTheUnloadedRestoredSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedOtherSongGivesBackTheUnloadedRestoredSong") }

        var s = waiting()
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        // Row 0 is Now Playing now, so Playlists is two rows down.
        send(&s, .wheel(2), .select, .playlistsLoaded(token: 1, playlists: [focusInfo]),
             .select, .tracksLoaded(token: 2, playlist: "focus", tracks: focus.tracks))
        send(&s, .select)  // the first Focus song
        #expect(s.current?.playlist == "focus" && s.current?.track != "f2" && s.loadPending)
        send(&s, .loadFailed("That song can’t play here", generation: s.playGen))
        #expect(s.current == TrackRef(playlist: "focus", track: "f2") && s.t == 20 && !s.isPlaying)
        #expect(s.resumePick == TrackRef(playlist: "focus", track: "f2"))
        let fx = send(&s, .transport(.playPause))
        #expect(moves(fx) == [.loadAt(trackID: "f2", context: "focus", at: 20, generation: s.playGen)])
    }

    /// Codex on set 10 (#900): Spotify plays no song without a list (`contextURI(for: nil)`), so
    /// a Spotify song with no list of ours (a station that Spotify played) is not kept: a saved
    /// one is removed at launch and shows nothing, and showing one removes the last spot.
    @MainActor @Test func aSpotifySongWithNoListIsNotKept() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSpotifySongWithNoListIsNotKept") }

        let station = ResumeSpot(service: .spotify, list: "", track: "spotify:track:x", t: 7)
        let saved = FakeSettings()
        ResumeSpot.save(station, to: saved)
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: AppState(), env: Dependencies(now: { 0 }, random: { _ in 0 }), settings: saved)
        #expect(store.state.resumeWaiting == nil && ResumeSpot(from: saved) == nil)
        var s = mainMenu()
        s.resumeWaiting = station
        #expect(!send(&s, .tick).contains(.readResumeSong(list: "", track: "spotify:track:x")))
        #expect(s.resumeWaiting == nil)
        var p = mainMenu()  // nothing plays, so Spotify's song is taken over
        send(&p, .adopted(track: "spotify:track:x", playlist: nil, playing: true, position: 3, generation: p.playGen))
        #expect(p.current?.track == "spotify:track:x" && p.resumeSpot == nil)  // a quit then removes the last spot: nothing shows
        p.service = .appleMusic
        #expect(p.resumeSpot != nil)  // Apple Music loads a song alone
    }

    /// Codex on set 10 (#900), checked against `SpotifyConnectPlayer.fail`: a failed load of
    /// the restored song sends `.loadFailed` alone the first time (no snapshot: nothing played
    /// before it), and `.loadFailed` then `.trackChanged` of the same song on a second try (the
    /// snapshot of the first try). Both keep the song paused, and Play tries again.
    @Test func aFailedSpotifyLoadOfTheRestoredSongKeepsItAsSpotifySendsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedSpotifyLoadOfTheRestoredSongKeepsItAsSpotifySendsIt") }

        var s = waiting()
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks), .transport(.playPause))
        send(&s, .loadFailed("That song can’t play here", generation: s.playGen))
        #expect(s.resumePick == TrackRef(playlist: "focus", track: "f2"))
        send(&s, .transport(.playPause))
        send(&s, .loadFailed("That song can’t play here", generation: s.playGen),
             .trackChanged("f2", playing: false, generation: s.playGen))
        #expect(s.current == TrackRef(playlist: "focus", track: "f2") && s.t == 20 && !s.isPlaying)
        #expect(s.resumePick == TrackRef(playlist: "focus", track: "f2"))
        let fx = send(&s, .transport(.playPause))
        #expect(moves(fx) == [.loadAt(trackID: "f2", context: "focus", at: 20, generation: s.playGen)])
    }

    /// Codex on #901: a Spotify song with no list taken over at launch, before the last run's
    /// song shows, removes the last spot too: it would come back at the next start instead.
    @MainActor @Test func aSpotifySongWithNoListAtLaunchRemovesTheLastSpot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSpotifySongWithNoListAtLaunchRemovesTheLastSpot") }

        let saved = FakeSettings()
        saved.values = ["setup.done": "true", "activate.done": "true"]  // the Store loads these over the state
        ResumeSpot.save(spot, to: saved)
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: mainMenu(), env: Dependencies(now: { 100 }, random: { _ in 0 }), settings: saved)
        #expect(store.state.resumeWaiting == spot)
        store.send(.adopted(track: "spotify:track:x", playlist: nil, playing: true, position: 3, generation: store.state.playGen))
        #expect(store.state.current?.track == "spotify:track:x" && store.state.resumeWaiting == nil)
        #expect(ResumeSpot(from: saved) == nil)
    }

    // MARK: CLA-338 (Jason 17:22 JST 12-15: "bring the song back faster, and make an early Play
    // wait for the last song")

    /// The restore reads the one saved song, not its whole list (Songs read every playlist and
    /// its covers: 7 s at a launch).
    @MainActor @Test func theRestoreReadsOnlyTheSavedSong() async {
        let saved = FakeSettings()
        saved.values = ["setup.done": "true", "activate.done": "true"]  // the Store loads these over the state
        ResumeSpot.save(spot, to: saved)
        let library = FakeLibrary()
        let store = Store(player: FakePlayer(), library: library, state: mainMenu(), env: Dependencies(now: { 100 }, random: { _ in 0 }), settings: saved)
        store.send(.tick)
        for _ in 0..<1000 where store.state.current == nil { await Task.yield() }
        #expect(library.fetches.contains("resume f2") && !library.fetches.contains("focus"))
        #expect(store.state.current == TrackRef(playlist: "focus", track: "f2") && store.state.resumePick != nil)
    }

    /// Play while the spot waits: nothing else starts; the song plays at its place once found,
    /// on Now Playing.
    @Test func aPlayWhileTheRestoreWaitsPlaysTheSavedSongAtItsPlace() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlayWhileTheRestoreWaitsPlaysTheSavedSongAtItsPlace") }

        var s = waiting()
        send(&s, .tick)
        let depth = s.stack.count
        let fx = send(&s, .play)
        #expect(s.current == nil && s.stack.count == depth && moves(fx).isEmpty)  // no Shuffle Songs
        #expect(s.resumeBox.value.playOnRestore)
        #expect(moves(send(&s, .play)).isEmpty && s.stack.count == depth)  // a second Play adds nothing
        let after = send(&s, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(moves(after) == [.loadAt(trackID: "f2", context: "focus", at: 20, generation: s.playGen)])
        #expect(s.isPlaying && s.top.screen == .now && s.current == TrackRef(playlist: "focus", track: "f2"))
        #expect(!s.resumeBox.value.playOnRestore)
    }

    /// No answer 2 s after that Play: Shuffle Songs plays, as before, and the spot goes.
    @Test func aPlayWhileTheRestoreWaitsShufflesAfter2s() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlayWhileTheRestoreWaitsShufflesAfter2s") }

        var s = waiting()
        send(&s, .tick, .play)
        let depth = s.stack.count
        send(&s, .tick, now: 101.9)
        #expect(s.stack.count == depth && s.resumeWaiting != nil)
        send(&s, .tick, now: 102.1)
        #expect(s.stack.count > depth && s.resumeWaiting == nil && !s.resumeBox.value.playOnRestore)
        send(&s, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks), now: 102.2)  // too late
        #expect(s.current?.track != "f2" || s.resumePick == nil)
    }

    /// A song gone from its list, or a read that failed, after that Play: Shuffle Songs.
    @Test func aPlayThenAGoneSongOrAFailedReadShufflesSongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlayThenAGoneSongOrAFailedReadShufflesSongs") }

        var s = waiting()
        send(&s, .tick, .play)
        let depth = s.stack.count
        send(&s, .resumeRead(list: "focus", track: "f2", tracks: []))
        #expect(s.stack.count > depth && !s.resumeBox.value.playOnRestore)
        var f = waiting()
        send(&f, .tick, .play, .resumeRead(list: "focus", track: "f2", tracks: nil))
        #expect(f.stack.count > depth && !f.resumeBox.value.playOnRestore)
    }

    /// A list pick while that Play waits wins: the restore shows nothing.
    @Test func aListPickWhileThePlayWaitsWins() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aListPickWhileThePlayWaitsWins") }

        var s = waiting()
        send(&s, .tick, .play)
        send(&s, openFocus(1))
        send(&s, .wheel(0), .select)  // plays Focus f0
        let fx = send(&s, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(s.current?.track == "f0" && s.resumePick == nil && moves(fx).isEmpty)
        #expect(!s.resumeBox.value.playOnRestore)
    }

    /// No music starts by itself: the app leaving the front or a sign-out forgets that Play.
    @Test func thePlayIsForgottenWhenTheAppLeavesTheFrontOrSignsOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlayIsForgottenWhenTheAppLeavesTheFrontOrSignsOut") }

        var s = waiting()
        send(&s, .tick, .play, .appInactive)
        #expect(!s.resumeBox.value.playOnRestore)
        let fx = send(&s, .appActive, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(moves(fx).isEmpty && !s.isPlaying && s.resumePick != nil)
        var o = waiting()
        send(&o, .tick, .play, .expire)
        #expect(!o.resumeBox.value.playOnRestore)
    }

    /// CTO on #904: the app's tick loop sends a `.tick` when an early Play has waited its 2 s,
    /// also when no other timer is due.
    @Test func theTickLoopWakesForTheEarlyPlaysLimit() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTickLoopWakesForTheEarlyPlaysLimit") }

        var s = waiting()
        send(&s, .tick, .play)
        #expect(!s.resumePlayDue(at: 101.9) && s.resumePlayDue(at: 102.0) && s.tickDue(at: 102.0))
        var quiet = waiting()
        send(&quiet, .tick)
        #expect(!quiet.resumePlayDue(at: 200))
    }

    /// CTO on #904: Play after a failed read (no read runs now) starts Shuffle Songs at once.
    @Test func aPlayAfterAFailedReadShufflesAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlayAfterAFailedReadShufflesAtOnce") }

        var s = waiting()
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: nil))
        let depth = s.stack.count
        send(&s, .play)
        #expect(s.stack.count > depth && !s.resumeBox.value.playOnRestore && s.resumeWaiting == nil)
    }

    /// CTO on #904: the one-song read finds a song that left its list. It shows with that list;
    /// Play loads it with the list, and the engine plays it alone (`QueueMatch.start` has no row:
    /// AppleMusicPlayer queues the one song). The screen follows the engine as for any song.
    @Test func aSongThatLeftItsListShowsAndPlaysAlone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongThatLeftItsListShowsAndPlaysAlone") }

        var s = waiting()
        let alone = Track(id: "f9", title: "f9", artist: "y", duration: 100)
        s.resumeWaiting = ResumeSpot(service: .spotify, list: "focus", track: "f9", t: 20)
        send(&s, .tick, .resumeRead(list: "focus", track: "f9", tracks: [alone]))
        #expect(s.current == TrackRef(playlist: "focus", track: "f9") && s.resumePick != nil)
        #expect(s.track(TrackRef(playlist: "focus", track: "f9"))?.title == "f9")  // its words show
        let fx = send(&s, .transport(.playPause))
        #expect(moves(fx) == [.loadAt(trackID: "f9", context: "focus", at: 20, generation: s.playGen)])
        let keys = focus.tracks.map { (id: $0.id, keys: SongKeys(ids: [$0.id], title: $0.title, artist: $0.artist)) }
        #expect(QueueMatch.start(of: "f9", keys: SongKeys(ids: ["f9"], title: "f9", artist: "y"), in: keys) == nil)
        send(&s, .trackChanged("f9", playing: true, generation: s.playGen))
        #expect(s.isPlaying && s.current?.track == "f9" && s.t == 20 && !s.loadPending)
    }

    /// Codex on #905: a list start that waits for its read, made after an early Play, wins: the
    /// restore answer then plays nothing and the list starts once read.
    @Test func aListStartThatWaitsForItsReadWinsOverAnEarlyPlay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aListStartThatWaitsForItsReadWinsOverAnEarlyPlay") }

        var s = waiting()
        send(&s, .tick, .play)
        #expect(s.resumeBox.value.playOnRestore)
        send(&s, .wheel(1), .select, .playlistsLoaded(token: 1, playlists: [focusInfo]))
        send(&s, .play)  // Play on the Focus row: not read yet, so it waits for its songs
        #expect(s.top.loading && s.startToken != nil && !s.resumeBox.value.playOnRestore)
        let fx = send(&s, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(moves(fx).isEmpty && s.top.screen == .tracks(playlist: "focus"))
        send(&s, .tracksLoaded(token: s.top.token, playlist: "focus", tracks: focus.tracks))
        #expect(s.current?.playlist == "focus" && s.top.screen == .now && s.resumePick == nil)
    }

    /// Codex on #907: MENU back from a list that waits for its songs leaves its start behind.
    /// A later early Play on the main menu still waits for the restore, and the answer plays it.
    @Test func anEarlyPlayAfterLeavingAWaitingListStillPlays() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEarlyPlayAfterLeavingAWaitingListStillPlays") }

        var s = waiting()
        send(&s, .wheel(1), .select, .playlistsLoaded(token: 1, playlists: [focusInfo]))
        send(&s, .play)  // Play on the Focus row: not read yet, so it waits for its songs
        #expect(s.top.loading && s.startToken != nil)
        send(&s, .menu, .menu)  // back to the main menu, the list never read
        #expect(s.top.screen == .main)
        send(&s, .tick, .play)
        #expect(s.resumeBox.value.playOnRestore)
        send(&s, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(s.current == TrackRef(playlist: "focus", track: "f2") && s.isPlaying)
    }

    /// CLA-338 (build 101 log 21:02): after a hold-Center add, the read by ID answered with the
    /// library copy, under its library ID. A one-song answer is the saved song: it shows paused
    /// under the saved ID, and an early Play plays it.
    @MainActor @Test func aOneSongAnswerUnderAnotherIDIsTheSavedSong() async {
        for early in [false, true] {
            let lib = FakeLibrary()
            var copy = focus.tracks[2]  // f2
            copy.id = "f2-library-copy"
            lib.resumeAnswer = [copy]
            let store = Store(player: FakePlayer(), library: lib, state: waiting(),
                              env: Dependencies(now: { 100 }, random: { _ in 0 }))
            store.send(.tick)
            if early { store.send(.play) }  // before the answer comes
            for _ in 0..<1000 where store.state.resumeBox.value.reading { await Task.yield() }
            #expect(store.state.current == TrackRef(playlist: "focus", track: "f2"), "early \(early)")
            #expect(store.state.isPlaying == early, "early \(early)")
        }
    }
}
