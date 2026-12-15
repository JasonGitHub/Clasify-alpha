import Testing
@testable import ClasifyCore

/// CLA-347 (Jason "ok" 22:48 JST 12-15): Play or Shuffle Songs with the list not read opens Now
/// Playing at once in its empty form (`Screen.nowLoading`), and the song fills in place.
@Suite struct PlayOpensNowTests {
    static let list = Playlist.likedSongsID
    static let loading = Screen.nowLoading(list: list)

    /// Runs `body` with the new form on (`AppState.playOpensNowOn`).
    static func on(_ body: () -> Void) { AppState.$playOpensNowOn.withValue(true, operation: body) }

    /// The main menu, Shuffle Songs selected (row 5), nothing read yet. Use it inside `on`.
    func menu() -> AppState {
        var s = mainMenu()
        send(&s, .wheel(5))
        #expect(s.rows(for: s.top)[s.top.sel] == .shuffleSongs)
        return s
    }

    @Test func shuffleSongsOpensTheEmptyNowPlayingAndTheSongFillsInWithNoSlide() {
        Self.on {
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
    }

    @Test func playWithNothingToResumeOpensItToo() {
        Self.on {
            var s = menu()
            send(&s, .wheel(-5))  // another row: Play does Shuffle Songs from any row
            #expect(send(&s, .play) == [.fetchTracks(token: 1, playlist: Self.list)])
            #expect(s.top.screen == Self.loading)
        }
    }

    @Test func withTheFlagOffThePhoneKeepsTheLoadingSongList() {
        var s = mainMenu()
        s.platform = .phone
        #expect(!s.playOpensNow)
        send(&s, .wheel(5), .select)
        #expect(s.top.screen == .tracks(playlist: Self.list) && s.top.loading)
    }

    @Test func aListAlreadyReadStartsAtOnce() {
        Self.on {
            var s = menu()
            s.library.insert(liked, at: 0); s.loadedTracks.insert(Self.list); s.readAt[Self.list] = 100
            send(&s, .select)
            #expect(s.stack.map(\.screen) == [.main, .now] && s.current?.track == "l0")
        }
    }

    @Test func aFailedReadGoesBackWithTheBuiltToast() {
        Self.on {
            var s = menu()
            send(&s, .select)
            let opened = s.navSeq
            send(&s, .tracksLoaded(token: 1, playlist: Self.list, tracks: nil))
            #expect(s.stack.map(\.screen) == [.main] && s.toast == "Can’t reach Spotify" && s.shuffleToken == nil)
            #expect(s.navSeq == opened + 1 && !s.navForward)  // a way back
        }
    }

    @Test func aReadThatLandsWhileOfflineGoesBackWithTheOfflineToast() {
        Self.on {
            var s = menu()
            send(&s, .select, .offline(true), .tracksLoaded(token: 1, playlist: Self.list, tracks: liked.tracks))
            #expect(s.stack.map(\.screen) == [.main] && s.toast == "You’re offline right now" && s.current == nil)
        }
    }

    @Test func offlineAtThePressOpensNothing() {
        Self.on {
            var s = menu()
            send(&s, .offline(true), .select)
            #expect(s.stack.map(\.screen) == [.main] && s.toast == "You’re offline right now")
        }
    }

    @Test func anEmptyListGoesBackWithNoSongs() {
        Self.on {
            var s = menu()
            send(&s, .select, .tracksLoaded(token: 1, playlist: Self.list, tracks: []))
            #expect(s.stack.map(\.screen) == [.main] && s.toast == "No songs" && s.current == nil)
        }
    }

    @Test func aListOfOnlyMissingSongsGoesBackWithTheMissingFileToast() {
        Self.on {
            var s = menu()
            let missing = [Track(id: "m0", title: "m0", artist: "x", duration: 10, missing: true)]
            send(&s, .select, .tracksLoaded(token: 1, playlist: Self.list, tracks: missing))
            #expect(s.stack.map(\.screen) == [.main] && s.toast == "Can’t find this song’s file" && s.current == nil)
        }
    }

    /// CTO: the no-slide rule holds only for the frame that arrives (its token).
    @Test func menuDropsTheStartAndANewStartArrivesWithNoSlide() {
        Self.on {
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
    }

    @Test func otherInputsDoNothingWhileTheSongComes() {
        Self.on {
            var s = menu()
            send(&s, .select)
            s.current = TrackRef(playlist: "focus", track: "f0"); s.isPlaying = true  // an older song still plays
            let before = s
            for input: Action in [.wheel(1), .wheel(-1), .select, .play, .next, .prev, .holdCenter, .toggleShuffle, .cycleRepeat] {
                #expect(send(&s, input).isEmpty)
                #expect(s.stack == before.stack && s.current == before.current && s.isPlaying && s.shuffle == before.shuffle)
            }
        }
    }

    @Test func aStartThatWaitsForTheStoredLoginReadsWhenItIsBack() {
        Self.on {
            var s = menu()
            s.signedIn = false; s.restoring = true
            #expect(send(&s, .select).isEmpty)  // waits for the login (CLA-120)
            #expect(s.top.screen == Self.loading && s.top.loading)
            let fx = send(&s, .restored(token: s.authAttempt, ok: true))
            #expect(fx.contains(.fetchTracks(token: s.top.token, playlist: Self.list)) && s.shuffleToken == s.top.token)
            send(&s, .tracksLoaded(token: s.top.token, playlist: Self.list, tracks: liked.tracks))
            #expect(s.stack.map(\.screen) == [.main, .now] && s.current?.track == "l0")
        }
    }

    @Test func aStartUnderAScreenThatLeavesReadsAgain() {
        Self.on {
            var s = menu()
            send(&s, .select)
            s.stack.append(Frame(screen: .spotifyApp)); s.spotifyApp = true  // the Mac's Spotify App screen over it
            let fx = send(&s, .select)  // "Linked": back to the start, whose read went stale under it
            #expect(s.top.screen == Self.loading && fx.contains(.fetchTracks(token: s.top.token, playlist: Self.list)))
            #expect(s.shuffleToken == s.top.token)
            send(&s, .tracksLoaded(token: s.top.token, playlist: Self.list, tracks: liked.tracks))
            #expect(s.stack.map(\.screen) == [.main, .now])
        }
    }

    /// CTO: Keep Screen On darkens the empty Now Playing as a list: 20 s with no touch (nothing plays).
    @Test func theScreenGoesDarkAsOnAListAfter20Seconds() {
        Self.on {
            var s = menu()
            s.platform = .phone; s.keepScreenOn = true; s.appFront = true
            send(&s, .select)
            #expect(s.top.screen == Self.loading)
            s.lastTouchAt = 100
            #expect(!s.darkDue(at: 119) && s.darkDue(at: 120))
            #expect(!s.idleNowDue(at: 200))  // no idle jump: nothing plays
        }
    }

    @Test func appClosedNamesItNowPlaying() {
        #expect(Self.loading.eventName == "now_playing")
    }
}
