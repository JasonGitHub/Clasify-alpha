import Testing
@testable import ClasifyCore

/// Plan 3 PR 1 (CLA-379): `AppState.coversInUse` and `MainArtHold`, moved from the phone's cover
/// loader with the same rules. A walk through the screens records which covers each one holds.
@Suite struct CoversInUseTests {
    /// Forty albums with one song each. Song `t<i>` has the small cover "s<i>" and the large
    /// cover "L<i>".
    func library() -> AppState {
        var s = withCoverFlow((0..<40).map { "Album " + ($0 < 10 ? "0" : "") + "\($0)" })
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            Track(id: t.id, title: t.title, artist: t.artist, duration: t.duration, coverID: "s\(i)",
                  album: t.album, largeCoverID: "L\(i)")
        }
        return s
    }

    /// The phone on Cover Flow, album 20 in the middle, song t20 playing.
    func phoneFlow() -> AppState {
        var s = library()
        s.platform = .phone
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t20")
        send(&s, .wheel(1), .select, now: 150)
        #expect(s.top.screen == .coverFlow && s.top.sel == 20)
        return s
    }

    func small(_ range: ClosedRange<Int>) -> Set<String> { Set(range.map { "s\($0)" }) }
    func large(_ range: ClosedRange<Int>) -> Set<String> { Set(range.map { "L\($0)" }) }

    @Test func theMainMenuHoldsItsSetAndTheNextBothSizes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMainMenuHoldsItsSetAndTheNextBothSizes") }

        var s = mainMenu()
        s.mainArt = [Track(id: "m", title: "m", artist: "a", duration: 1, coverID: "m1", largeCoverID: "M1")]
        s.nextArt = [Track(id: "n", title: "n", artist: "a", duration: 1, coverID: "n1", largeCoverID: "N1")]
        #expect(s.coversInUse(now: 0) == ["m1", "M1", "n1", "N1"])
        // Not a half screen: the panel does not show, so its covers are not in use.
        s.stack.append(Frame(screen: .settings))
        #expect(s.coversInUse(now: 0) == [])
    }

    @Test func coverFlowHoldsTheMiddleAndSevenOnEachSideAndTheLargeNearTheMiddle() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowHoldsTheMiddleAndSevenOnEachSideAndTheLargeNearTheMiddle") }

        let s = phoneFlow()
        // Small: 13...27. Large: 18...22 and the playing song's. The next song's small cover is s21.
        #expect(s.coversInUse(large: true, now: 200) == small(13...27).union(large(18...22)))
        #expect(s.coversInUse(large: false, now: 200) == small(13...27))
    }

    /// Plan 3 PR 3 (the glide step of the cover ask test): during a drag the strip draws around
    /// where it shows, not around `sel`: between two places, 7 beyond each of the two nearest,
    /// and the large covers around the nearest place.
    @Test func aDragHoldsTheCoversAroundWhereTheStripShows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDragHoldsTheCoversAroundWhereTheStripShows") }

        var s = phoneFlow()
        s.flowGesture = .drag(start: 19.5, travel: 0)
        #expect(s.coverFlowShownPos(at: 200) == 19.5)
        #expect(s.coversInUse(large: true, now: 200) == small(12...27).union(large(18...22)))
        s.flowGesture = .drag(start: 18.4, travel: 0)
        #expect(s.coversInUse(large: true, now: 200) == small(11...26).union(large(16...20)))
        // The ends: no cover past the list.
        s.flowGesture = .drag(start: 0.5, travel: 0)
        #expect(s.coversInUse(large: false, now: 200) == small(0...8).union(["s20", "s21"]))
        // At rest: as before.
        s.flowGesture = nil
        #expect(s.coverFlowShownPos(at: 200) == nil)
        #expect(s.coversInUse(large: true, now: 200) == small(13...27).union(large(18...22)))
    }

    @Test func theSongPanelKeepsCoverFlowsCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSongPanelKeepsCoverFlowsCovers") }

        var s = phoneFlow()
        s.stack.append(Frame(screen: .albumPanel(album: "spotify:album:20")))
        #expect(s.coversInUse(large: true, now: 200) == small(13...27).union(large(18...22)))
    }

    /// Now Playing that was not reached by the cover's flight (the song is from Liked Songs, not
    /// the middle album): Cover Flow's strip is not drawn, so only the playing and next songs.
    @Test func plainNowPlayingOverCoverFlowHoldsOnlyThePlayingSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) plainNowPlayingOverCoverFlowHoldsOnlyThePlayingSong") }

        var s = phoneFlow()
        s.stack.append(Frame(screen: .now))
        #expect(!s.nowOverCovers && s.coverFlowHeldFrame == nil)
        #expect(s.coversInUse(large: true, now: 200) == ["s20", "L20", "s21"])
        #expect(s.coversInUse(large: false, now: 200) == ["s20", "s21"])
    }

    /// Plan 3 PR 3 (the 153 loop): Now Playing reached by the cover's flight keeps Cover Flow's
    /// strip built under it for the flight back, so its covers stay in use, from the covers
    /// (`nowOverCovers`) and from the song panel (`nowOverPanel`).
    @Test func nowPlayingReachedByTheFlightHoldsCoverFlowsCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nowPlayingReachedByTheFlightHoldsCoverFlowsCovers") }

        var s = phoneFlow()
        s.current = TrackRef(playlist: "spotify:album:20", track: "t20")
        var covers = s
        covers.stack.append(Frame(screen: .now))
        #expect(covers.nowOverCovers)
        #expect(covers.coversInUse(large: true, now: 200) == small(13...27).union(large(18...22)))
        var panel = s
        panel.stack.append(Frame(screen: .albumPanel(album: "spotify:album:20")))
        panel.stack.append(Frame(screen: .now))
        #expect(panel.nowOverPanel)
        #expect(panel.coversInUse(large: true, now: 200) == small(13...27).union(large(18...22)))
        // Held for the flight back, but no new load: all but the playing song's covers.
        #expect(covers.coversHeldForTheFlightBack(large: true, now: 200) == small(13...27).union(large(18...22)).subtracting(["s20", "L20"]))
        #expect(s.coversHeldForTheFlightBack(large: true, now: 200).isEmpty)  // Cover Flow itself shows
        // The next song's cover is not hold-only, so it still loads ahead (Codex on #1130).
        var two = s  // Liked Songs plays t20 from album 20's panel: the next song, t21, is in the strip
        two.current = TrackRef(playlist: Playlist.likedSongsID, track: "t20")
        two.stack.append(Frame(screen: .albumPanel(album: "spotify:album:20")))
        two.stack.append(Frame(screen: .now))
        #expect(two.nowOverPanel)
        #expect(two.coversInUse(large: true, now: 200).contains("s21"))
        #expect(!two.coversHeldForTheFlightBack(large: true, now: 200).contains("s21"))
        // Offline the flight is a plain slide: nothing under Now Playing is drawn.
        covers.offline = true
        #expect(!covers.nowOverCovers)
        #expect(covers.coversInUse(large: true, now: 200) == ["s20", "L20"])
    }

    @Test func theLastSongHasNoNextCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLastSongHasNoNextCover") }

        var s = library()
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t39")
        s.stack.append(Frame(screen: .now))
        #expect(s.coversInUse(large: true, now: 0) == ["s39", "L39"])
    }

    @Test func thePayScreenHoldsTheWaitingSongsCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePayScreenHoldsTheWaitingSongsCover") }

        var s = mainMenu()
        s.payTrack = Track(id: "p", title: "p", artist: "a", duration: 1, coverID: "p1", largeCoverID: "P1")
        s.stack.append(Frame(screen: .pay))
        #expect(s.coversInUse(large: true, now: 0) == ["p1"])
        s.stack.removeLast()
        s.stack.append(Frame(screen: .settings))
        #expect(s.coversInUse(large: true, now: 0) == [])
    }

    // MARK: MainArtHold

    func menu(_ small: String, _ large: String) -> AppState {
        var s = mainMenu()
        s.mainArt = [Track(id: small, title: small, artist: "a", duration: 1, coverID: small, largeCoverID: large)]
        return s
    }

    @Test func theHoldSwitchesOnlyWhenTheNewSetIsLoadedAndKeepsTheOldOneForTheFade() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theHoldSwitchesOnlyWhenTheNewSetIsLoadedAndKeepsTheOldOneForTheFade") }

        var hold = MainArtHold()
        var loaded: Set<String> = []
        // The first set: nothing shown yet, so it switches at once.
        #expect(hold.held(in: menu("m1", "M1"), large: false, now: 0) { loaded.contains($0) } == ["m1", "M1"])
        loaded = ["m1"]
        // A new set with no cover loaded while the old one is: the panel keeps the old one.
        #expect(hold.held(in: menu("m2", "M2"), large: false, now: 3) { loaded.contains($0) } == ["m1", "M1"])
        // The new set's first cover loads: it switches and the old set stays for the fade.
        loaded.insert("m2")
        #expect(hold.held(in: menu("m2", "M2"), large: false, now: 4) { loaded.contains($0) } == ["m1", "M1", "m2", "M2"])
        #expect(hold.held(in: menu("m2", "M2"), large: false, now: 4 + MainArtHold.fadeHold - 0.1) { loaded.contains($0) }
            == ["m1", "M1", "m2", "M2"])
        #expect(hold.held(in: menu("m2", "M2"), large: false, now: 4 + MainArtHold.fadeHold) { loaded.contains($0) } == ["m2", "M2"])
    }

    @Test func onThePhoneTheLargeCoverDecidesTheSwitch() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onThePhoneTheLargeCoverDecidesTheSwitch") }

        var hold = MainArtHold()
        var loaded: Set<String> = []
        #expect(hold.held(in: menu("m1", "M1"), large: true, now: 0) { loaded.contains($0) } == ["M1"])
        loaded = ["M1", "m2"]  // only the small cover of the new set
        #expect(hold.held(in: menu("m2", "M2"), large: true, now: 3) { loaded.contains($0) } == ["M1"])
        loaded.insert("M2")
        #expect(hold.held(in: menu("m2", "M2"), large: true, now: 4) { loaded.contains($0) } == ["M1", "M2"])
    }

    @Test func leavingTheMenuKeepsItsCoversWhileTheNextScreenSlidesIn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) leavingTheMenuKeepsItsCoversWhileTheNextScreenSlidesIn") }

        var hold = MainArtHold()
        var s = menu("m1", "M1")
        _ = hold.held(in: s, large: false, now: 0) { _ in false }
        s.stack.append(Frame(screen: .settings))
        #expect(hold.held(in: s, large: false, now: 10) { _ in true } == ["m1", "M1"])
        #expect(hold.held(in: s, large: false, now: 10 + MainArtHold.leaveHold - 0.1) { _ in true } == ["m1", "M1"])
        #expect(hold.held(in: s, large: false, now: 10 + MainArtHold.leaveHold) { _ in true } == [])
        // Back on the menu: nothing is shown, so the set switches at once.
        s.stack.removeLast()
        #expect(hold.held(in: s, large: false, now: 11) { _ in true } == ["m1", "M1"])
    }
}

/// Plan 3 PR 3: covers that leave the covers in use stay held while the screen slides out.
@Suite struct CoverLeaveHoldTests {
    @Test func aCoverThatLeavesStaysHeldForTheSlide() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverThatLeavesStaysHeldForTheSlide") }

        var hold = CoverLeaveHold()
        #expect(hold.held(inUse: ["a", "b"], now: 0) == ["a", "b"])
        #expect(hold.held(inUse: ["b", "c"], now: 1) == ["a", "b", "c"])
        #expect(hold.held(inUse: ["b", "c"], now: 1 + CoverLeaveHold.leaveHold - 0.01) == ["a", "b", "c"])
        #expect(hold.held(inUse: ["b", "c"], now: 1 + CoverLeaveHold.leaveHold) == ["b", "c"])
        // A cover that comes back is held at once, and its leave time starts again.
        #expect(hold.held(inUse: ["c"], now: 2) == ["b", "c"])
        #expect(hold.held(inUse: ["b"], now: 2.2) == ["b", "c"])
        #expect(hold.held(inUse: ["b"], now: 2.6) == ["b", "c"])
        #expect(hold.held(inUse: ["b"], now: 2.7) == ["b"])
    }

    @Test func leavingCoverFlowKeepsItsStripForTheDoors() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) leavingCoverFlowKeepsItsStripForTheDoors") }

        var s = withCoverFlow((0..<40).map { "Album " + ($0 < 10 ? "0" : "") + "\($0)" })
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            Track(id: t.id, title: t.title, artist: t.artist, duration: t.duration, coverID: "s\(i)", album: t.album)
        }
        s.platform = .phone
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t20")
        send(&s, .wheel(1), .select, now: 150)
        var hold = CoverLeaveHold()
        let strip = hold.held(inUse: s.coversInUse(large: true, now: 0), now: 0)
        #expect(strip.count == 15)
        s.stack.removeLast()  // MENU: the doors close over the strip
        #expect(hold.held(inUse: s.coversInUse(large: true, now: 0.25), now: 0.25).isSuperset(of: strip))
        #expect(hold.held(inUse: s.coversInUse(large: true, now: 0.7), now: 0.7).isSuperset(of: strip))
        let after = hold.held(inUse: s.coversInUse(large: true, now: 0.8), now: 0.8)
        #expect(!after.contains("s13") && !after.contains("s27") && after.contains("s20"))
    }
}
