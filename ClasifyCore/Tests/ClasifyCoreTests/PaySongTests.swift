import Testing
@testable import ClasifyCore

/// Pay screen 2b (Jason 02:06 JST 12-08): the screen shows the song that waits (a copy at lock
/// time) as "UP NEXT", or where it stopped at the 10-minute lock (the bar); no song: the box.
@Suite struct PaySongTests {
    let launch = BetaBuild(signed: 1000, number: 600, launch: true)
    let spot = WindowSpot(area: 4, mainScreen: true, screens: 1, width: 1512, height: 982)

    func free(_ s: AppState = mainMenu()) -> AppState {
        var s = s
        s.beta = launch
        s.activated = false
        return s
    }

    /// Song 4 pressed: that song, "UP NEXT", no bar. A list that loads again does not change it.
    @Test func thePressedSongIsUpNext() {
        var s = free()
        s.freeSongs = ["f5", "f6", "f7"]
        send(&s, openFocus(1))
        send(&s, .wheel(2), .select)
        #expect(s.top.screen == .pay && s.payResume?.track == "f2")
        #expect(s.payTrack?.id == "f2" && s.payTrack == s.track(TrackRef(playlist: "focus", track: "f2")) && s.payAt == nil)
    }

    /// The 10 minutes end during a song: that song and where it stopped.
    @Test func theTimeLockKeepsThePlace() {
        var s = free(playing(0))
        s.t = 161
        s.freeSeconds = freeTimeLimit - 10
        send(&s, .window(spot), now: 100)
        send(&s, .tick, now: 110)
        #expect(s.top.screen == .pay && s.payTrack?.id == "f0" && s.payAt == 161 && s.t == 0)
    }

    /// The 10 minutes end during a Settings sign-in over a song: the same.
    @Test func theTimeLockDuringASignInKeepsThePlace() {
        var s = free(playing(0))
        s.t = 42
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        s.top.sel = s.rows(for: s.top).count - 1
        send(&s, .select, now: 100)
        #expect(s.top.screen == .pay && s.payTrack == nil)
        s.freeSeconds = freeTimeLimit - 5
        send(&s, .window(spot), now: 100)
        send(&s, .tick, now: 105)
        #expect(s.payTrack?.id == "f0" && s.payAt == 42)
    }

    /// No song (a launch while locked, 10 minutes with nothing played): the box.
    @Test func noSongShowsTheBox() {
        var s = free()
        s.freeSeconds = freeTimeLimit
        send(&s, .tick)
        #expect(s.top.screen == .pay && s.payTrack == nil && s.payAt == nil)
    }

    /// "It's yours." plays the song from 0:00, as built, and the copy goes.
    @Test func theUnlockClearsTheSong() {
        var s = free(playing(0))
        s.t = 161
        s.freeSeconds = freeTimeLimit - 10
        send(&s, .window(spot), now: 100)
        send(&s, .tick, now: 110)
        send(&s, .activation(.active(), request: s.activateRequest), now: 111)
        send(&s, .tick, now: 111 + payJoinedBeat)
        #expect(s.top.screen == .now && s.current?.track == "f0" && s.t == 0 && s.payTrack == nil && s.payAt == nil)
    }
}
