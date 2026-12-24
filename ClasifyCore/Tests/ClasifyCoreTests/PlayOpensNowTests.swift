import Testing
@testable import ClasifyCore

/// CLA-347 (Jason "ok" 22:48 JST 12-15): Play or Shuffle Songs with the list not read opens Now
/// Playing at once in its empty form (`Screen.nowLoading`), and the song fills in place.
@Suite struct PlayOpensNowTests {
    static let list = Playlist.likedSongsID
    static let loading = Screen.nowLoading(list: list)

    /// The iPhone's main menu, Shuffle Songs selected (row 5), nothing read yet.
    func menu() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        send(&s, .wheel(5))
        #expect(s.rows(for: s.top)[s.top.sel] == .shuffleSongs)
        return s
    }

    @Test func shuffleSongsOpensTheEmptyNowPlayingAndTheSongFillsInWithNoSlide() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) shuffleSongsOpensTheEmptyNowPlayingAndTheSongFillsInWithNoSlide") }

        var s = menu()
        let seq = s.navSeq
        #expect(send(&s, .select) == [.fetchTracks(token: 1, playlist: Self.list)])
        #expect(s.top.screen == Self.loading && s.top.loading && s.current == nil && s.stack.count == 2)
        #expect(s.navSeq == seq + 1 && s.navForward)  // it slides in, as a push
        let opened = s.navSeq
        let load: [Effect] = [.setShuffle(true), .setRepeat(.off), .load(trackID: "l0", context: "liked", autoplay: true, generation: 1)]
        #expect(send(&s, .tracksLoaded(token: 1, playlist: Self.list, tracks: liked.tracks)) == load)
        #expect(s.stack.map(\.screen) == [.main, .now] && s.current?.track == "l0" && s.shuffleToken == nil)
        #expect(s.navSeq == opened)  // the same screen: the song fills in, no slide
        send(&s, .menu)
        #expect(s.top.screen == .main && s.rows(for: s.top)[s.top.sel] == .shuffleSongs)
    }

    @Test func playWithNothingToResumeOpensItToo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playWithNothingToResumeOpensItToo") }

        var s = menu()
        send(&s, .wheel(-5))  // another row: Play does Shuffle Songs from any row
        #expect(send(&s, .play) == [.fetchTracks(token: 1, playlist: Self.list)])
        #expect(s.top.screen == Self.loading)
    }

    @Test func theMacKeepsTheLoadingSongList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacKeepsTheLoadingSongList") }

        #expect(Features(.phone).playOpensNow)
        #expect(!Features(.mac).playOpensNow && !Features(.macStore).playOpensNow)
        var s = mainMenu()
        send(&s, .wheel(5), .select)
        #expect(s.top.screen == .tracks(playlist: Self.list) && s.top.loading)
    }

    @Test func aListAlreadyReadStartsAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aListAlreadyReadStartsAtOnce") }

        var s = menu()
        s.library.insert(liked, at: 0); s.loadedTracks.insert(Self.list); s.readAt[Self.list] = 100
        send(&s, .select)
        #expect(s.stack.map(\.screen) == [.main, .now] && s.current?.track == "l0")
    }

    @Test func aFailedReadGoesBackWithTheBuiltToast() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedReadGoesBackWithTheBuiltToast") }

        var s = menu()
        send(&s, .select)
        let opened = s.navSeq
        send(&s, .tracksLoaded(token: 1, playlist: Self.list, tracks: nil))
        #expect(s.stack.map(\.screen) == [.main] && s.toast == "Can’t reach Spotify" && s.shuffleToken == nil)
        #expect(s.navSeq == opened + 1 && !s.navForward)  // a way back
    }

    @Test func aReadThatLandsWhileOfflineGoesBackWithTheOfflineToast() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReadThatLandsWhileOfflineGoesBackWithTheOfflineToast") }

        var s = menu()
        send(&s, .select, .offline(true), .tracksLoaded(token: 1, playlist: Self.list, tracks: liked.tracks))
        #expect(s.stack.map(\.screen) == [.main] && s.toast == "You’re offline right now" && s.current == nil)
    }

    @Test func offlineAtThePressOpensNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offlineAtThePressOpensNothing") }

        var s = menu()
        send(&s, .offline(true), .select)
        #expect(s.stack.map(\.screen) == [.main] && s.toast == "You’re offline right now")
    }

    @Test func anEmptyListGoesBackWithNoSongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEmptyListGoesBackWithNoSongs") }

        var s = menu()
        send(&s, .select, .tracksLoaded(token: 1, playlist: Self.list, tracks: []))
        #expect(s.stack.map(\.screen) == [.main] && s.toast == "No songs" && s.current == nil)
    }

    @Test func aListOfOnlyMissingSongsGoesBackWithTheMissingFileToast() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aListOfOnlyMissingSongsGoesBackWithTheMissingFileToast") }

        var s = menu()
        let missing = [Track(id: "m0", title: "m0", artist: "x", duration: 10, missing: true)]
        send(&s, .select, .tracksLoaded(token: 1, playlist: Self.list, tracks: missing))
        #expect(s.stack.map(\.screen) == [.main] && s.toast == "Can’t find this song’s file" && s.current == nil)
    }

    /// CTO: the no-slide rule holds only for the frame that arrives (its token).
    @Test func menuDropsTheStartAndANewStartArrivesWithNoSlide() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) menuDropsTheStartAndANewStartArrivesWithNoSlide") }

        var s = menu()
        send(&s, .select, .menu)
        #expect(s.stack.map(\.screen) == [.main])
        #expect(send(&s, .tracksLoaded(token: 1, playlist: Self.list, tracks: liked.tracks)).isEmpty)  // late: dropped
        #expect(s.stack.map(\.screen) == [.main] && s.current == nil)
        #expect(send(&s, .select) == [.fetchTracks(token: 2, playlist: Self.list)])
        let opened = s.navSeq
        send(&s, .tracksLoaded(token: 2, playlist: Self.list, tracks: liked.tracks))
        #expect(s.stack.map(\.screen) == [.main, .now] && s.navSeq == opened)
    }

    @Test func otherInputsDoNothingWhileTheSongComes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) otherInputsDoNothingWhileTheSongComes") }

        var s = menu()
        send(&s, .select)
        s.current = TrackRef(playlist: "focus", track: "f0"); s.isPlaying = true  // an older song still plays
        let before = s
        for input: Action in [.wheel(1), .wheel(-1), .select, .play, .next, .prev, .holdCenter, .toggleShuffle, .cycleRepeat] {
            #expect(send(&s, input).isEmpty)
            #expect(s.stack == before.stack && s.current == before.current && s.isPlaying && s.shuffle == before.shuffle)
        }
    }

    @Test func aStartThatWaitsForTheStoredLoginReadsWhenItIsBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStartThatWaitsForTheStoredLoginReadsWhenItIsBack") }

        var s = menu()
        s.signedIn = false; s.restoring = true
        #expect(send(&s, .select).isEmpty)  // waits for the login (CLA-120)
        #expect(s.top.screen == Self.loading && s.top.loading)
        let fx = send(&s, .restored(token: s.authAttempt, ok: true))
        #expect(fx.contains(.fetchTracks(token: s.top.token, playlist: Self.list)) && s.shuffleToken == s.top.token)
        send(&s, .tracksLoaded(token: s.top.token, playlist: Self.list, tracks: liked.tracks))
        #expect(s.stack.map(\.screen) == [.main, .now] && s.current?.track == "l0")
    }

    @Test func aStartUnderAScreenThatLeavesReadsAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStartUnderAScreenThatLeavesReadsAgain") }

        var s = menu()
        send(&s, .select)
        s.stack.append(Frame(screen: .spotifyApp)); s.spotifyApp = true  // the Mac's Spotify App screen over it
        let fx = send(&s, .select)  // "Linked": back to the start, whose read went stale under it
        #expect(s.top.screen == Self.loading && fx.contains(.fetchTracks(token: s.top.token, playlist: Self.list)))
        #expect(s.shuffleToken == s.top.token)
        send(&s, .tracksLoaded(token: s.top.token, playlist: Self.list, tracks: liked.tracks))
        #expect(s.stack.map(\.screen) == [.main, .now])
    }

    /// CTO: Keep Screen On darkens the empty Now Playing as a list: 20 s with no touch (nothing plays).
    @Test func theScreenGoesDarkAsOnAListAfter20Seconds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theScreenGoesDarkAsOnAListAfter20Seconds") }

        var s = menu()
        s.keepScreenOn = true; s.appFront = true
        send(&s, .select)
        #expect(s.top.screen == Self.loading)
        s.lastTouchAt = 100
        #expect(!s.darkDue(at: 119) && s.darkDue(at: 120))
        #expect(!s.idleNowDue(at: 200))  // no idle jump: nothing plays
    }

    @Test func appClosedNamesItNowPlaying() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) appClosedNamesItNowPlaying") }

        #expect(Self.loading.eventName == "now_playing")
    }
}
