import Testing
@testable import ClasifyCore

/// CLA-331 (Jason 13:25 JST 12-15): after a restart the last song shows paused, at its place,
/// and plays only on Play.
@Suite struct ResumeRestoreTests {
    let spot = ResumeSpot(service: .spotify, list: "focus", track: "f2", t: 40)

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
            case .load, .resume, .next, .prev, .seek: true
            default: false
            }
        }
    }

    @Test func theSavedSongShowsPausedAtItsPlaceOnceItsListIsRead() {
        var s = waiting()
        let fx = send(&s, .tick)
        #expect(fx.contains(.readResumeSong(list: "focus", track: "f2")))
        #expect(s.current == nil)  // nothing shows before the read
        #expect(!send(&s, .tick).contains(.readResumeSong(list: "focus", track: "f2")))  // one read at a time
        let after = send(&s, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        #expect(s.current == TrackRef(playlist: "focus", track: "f2") && s.t == 40 && !s.isPlaying)
        #expect(s.resumePick == TrackRef(playlist: "focus", track: "f2") && s.resumeWaiting == nil)
        #expect(s.track(TrackRef(playlist: "focus", track: "f2"))?.title == "f2")  // its words show
        #expect(moves(after).isEmpty)
    }

    /// CTO point d: a restored song never loads or plays without a Play input.
    @Test func aRestoredSongNeverLoadsWithoutPlay() {
        var s = waiting()
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        var fx = send(&s, .tick, .wheel(1), .wheel(-1), .activated, .offline(false), .appInactive, .appActive, .next)
        fx += send(&s, .select)  // the top row: Now Playing
        fx += send(&s, .wheel(3), .menu, .tick)
        #expect(moves(fx).isEmpty)
        #expect(s.t == 40 && !s.isPlaying && s.resumePick != nil)
        // ⏮ goes back to the start of the song, with nothing sent.
        #expect(moves(send(&s, .prev)).isEmpty && s.t == 0 && s.resumePick != nil)
    }

    @Test func playLoadsTheRestoredSongWithItsListAtItsPlace() {
        var s = waiting()
        send(&s, .tick, .resumeRead(list: "focus", track: "f2", tracks: focus.tracks))
        let gen = s.playGen
        let fx = send(&s, .transport(.playPause))
        #expect(fx.contains(.load(trackID: "f2", context: "focus", autoplay: true, generation: gen + 1)))
        #expect(fx.contains(.seek(40, generation: gen + 2)))
        #expect(s.isPlaying && s.resumePick == nil && s.current == TrackRef(playlist: "focus", track: "f2"))
        // A second press pauses as for any song.
        #expect(send(&s, .transport(.playPause)).contains(.pause) && !s.isPlaying)
    }

    /// A song with no list of ours (a Spotify station) loads alone.
    @Test func aSongWithNoListLoadsAlone() {
        var s = mainMenu()
        s.resumeWaiting = ResumeSpot(service: .spotify, list: "", track: "spotify:track:x", t: 0)
        #expect(send(&s, .tick).contains(.readResumeSong(list: "", track: "spotify:track:x")))
        let song = Track(id: "spotify:track:x", title: "x", artist: "y", duration: 100)
        send(&s, .resumeRead(list: "", track: "spotify:track:x", tracks: [song]))
        let fx = send(&s, .transport(.playPause))
        #expect(fx.contains(.load(trackID: "spotify:track:x", context: nil, autoplay: true, generation: s.playGen)))
        #expect(!fx.contains { if case .seek = $0 { true } else { false } })  // at 0: no seek
    }

    @Test func aSongGoneFromItsListDropsTheSpot() {
        var s = waiting()
        send(&s, .tick)
        send(&s, .resumeRead(list: "focus", track: "f2", tracks: Array(focus.tracks.prefix(2))))
        #expect(s.current == nil && s.resumeWaiting == nil && s.resumePick == nil)
        #expect(!send(&s, .tick, .activated).contains(.readResumeSong(list: "focus", track: "f2")))
    }

    @Test func aFailedReadTriesAgainWhenTheNetworkComesBack() {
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
        var s = waiting()
        s.offline = true
        #expect(!send(&s, .tick).contains(.readResumeSong(list: "focus", track: "f2")))
        var out = afterSetup()  // the login screen: not signed in
        out.resumeWaiting = spot
        #expect(!send(&out, .tick).contains(.readResumeSong(list: "focus", track: "f2")) && out.resumeWaiting == spot)
    }

    /// A song on screen first (Spotify's own, or a pick) wins; so does another service.
    @Test func aSongOnScreenFirstOrAnotherServiceDropsTheSpot() {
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
        let saved = FakeSettings()
        ResumeSpot.save(spot, to: saved)
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: AppState(), env: Dependencies(now: { 0 }, random: { _ in 0 }), settings: saved)
        #expect(store.state.resumeWaiting == spot)
        ResumeSpot.save(ResumeSpot(service: .appleMusic, list: "p", track: "i.1", t: 3), to: saved)
        let other = Store(player: FakePlayer(), library: FakeLibrary(), state: AppState(), env: Dependencies(now: { 0 }, random: { _ in 0 }), settings: saved)
        #expect(other.state.resumeWaiting == nil)
    }
}
