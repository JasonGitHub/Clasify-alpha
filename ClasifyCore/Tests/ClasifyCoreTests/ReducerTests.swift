import Testing
@testable import ClasifyCore

func tracks(_ p: String, _ n: Int, _ d: Double) -> [Track] {
    (0..<n).map { Track(id: "\(p)\($0)", title: "\(p)\($0)", artist: "x", duration: d) }
}

let liked = Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: tracks("l", 2, 10))
let focus = Playlist(id: "focus", name: "Focus", tracks: tracks("f", 8, 30))
let library = [liked, focus]
/// Focus as the playlist list has it: a name and a count, no tracks.
let focusInfo = Playlist(id: "focus", name: "Focus", tracks: [], trackCount: 8)

/// Opens Playlists (under Cover Flow), then Focus, with fresh reads that use tokens `first` and `first + 1`.
func openFocus(_ first: Int) -> [Action] {
    [.wheel(1), .select, .playlistsLoaded(token: first, playlists: [focusInfo]),
     .select, .tracksLoaded(token: first + 1, playlist: "focus", tracks: focus.tracks)]
}

@discardableResult
func send(_ s: inout AppState, _ actions: Action..., now: Double = 100) -> [Effect] {
    let e = Dependencies(now: { now }, random: { _ in 0 })
    return reduceDeep(&s, actions, e).filter(\.isNotTrack)  // BetaEventTests checks `.track`
}

@discardableResult
func send(_ s: inout AppState, _ actions: [Action]) -> [Effect] {
    let e = Dependencies(now: { 100 }, random: { _ in 0 })
    return reduceDeep(&s, actions, e).filter(\.isNotTrack)
}

extension Effect {
    var isNotTrack: Bool { if case .track = self { false } else { true } }
}

/// A later launch: the first launch setup ended before, so the login screen shows first.
/// The first-time hints (card BA) ended before too: `HintTests` clears them.
func afterSetup() -> AppState {
    var s = AppState()
    s.setupDone = true
    s.activated = true  // CLA-156: the gate is always on; this Mac activated before
    s.hintsDone = Set(Hint.allCases)
    return s
}

/// CLA-156: a new state on a Mac that activated before (the gate is always on), for tests of
/// the first setup that are not about Activate.
func activatedMac() -> AppState {
    var s = AppState()
    s.activated = true
    return s
}

/// Signed in on the main menu. Nothing of the library is read yet. A press on "You’re in"
/// goes on at once.
func mainMenu() -> AppState {
    var s = afterSetup()
    send(&s, .select, .authDone(token: 1, ok: true), .select)
    return s
}

/// Playing Focus track `i` on the Now Playing screen.
func playing(_ i: Int = 0) -> AppState {
    var s = mainMenu()
    send(&s, openFocus(1))
    send(&s, .wheel(i), .select)
    return s
}

@Suite struct ReducerTests {
    @Test func wheelMovesSelectionScrollsAndSetsVolume() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) wheelMovesSelectionScrollsAndSetsVolume") }

        var s = mainMenu()
        send(&s, .wheel(-3))
        #expect(s.top.sel == 0)
        send(&s, .wheel(99))
        #expect(s.top.sel == 6)  // clamped to last row

        s = playing()
        send(&s, .menu, .wheel(7))  // back to Focus tracks: 5 rows, with the bar too
        #expect(s.top.sel == 7 && s.top.off == 3)
        send(&s, .menu, .menu)
        #expect(s.rows(for: s.top)[s.top.sel] == .playlists)  // the row picked before the song played
        send(&s, .wheel(-2), .select)  // Now Playing, at the top
        #expect(send(&s, .wheel(-2)) == [.setVolume(50)])
        #expect(s.overlayUntil == 101.5)
        #expect(send(&s, .select, .wheel(2)) == [.seek(10, generation: 2)])  // scrub
    }

    @Test func listKeepsTheSelectionInTheRowsThatShow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) listKeepsTheSelectionInTheRowsThatShow") }

        var s = mainMenu()
        send(&s, openFocus(1))
        send(&s, .wheel(7))
        #expect(s.shownRows == 5 && s.top.sel == 7 && s.top.off == 3)
        send(&s, .select, .menu)  // play track 7, then back: the rows stay
        #expect(s.shownRows == 5 && s.top.sel == 7 && s.top.off == 3)
        send(&s, .wheel(-1))  // the selection moves up, the rows stay
        #expect(s.top.sel == 6 && s.top.off == 3)
        send(&s, .wheel(-6))
        #expect(s.top.sel == 0 && s.top.off == 0)
    }

    @Test func selectPushesScreensAndTogglesSettings() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) selectPushesScreensAndTogglesSettings") }

        var s = mainMenu()
        send(&s, .wheel(6), .select)
        #expect(s.top.screen == .settings)
        send(&s, .wheel(1), .select, .wheel(1), .select, .select)  // Service is the first row (card BM)
        #expect(s.shuffle && s.repeatMode == .one)
        #expect(s.skin == .pocket && s.toast.isEmpty && s.isHalf(.main) && s.isHalf(.playlists))  // CLA-219: covers always
        #expect(!s.rows(for: s.top).contains(.skin))  // only the Pocket skin in 1.0
        #expect(s.rows(for: s.top).count == 8)  // no Playback engine, EQ, Skin, Now Playing Bar (CLA-174) or Album Art (CLA-219) row
    }

    @Test func deviceColorGoesBlackSilverBlack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) deviceColorGoesBlackSilverBlack") }

        var s = mainMenu()
        send(&s, .wheel(6), .select)
        #expect(s.rows(for: s.top) == [.service, .shuffle, .repeatMode, .deviceColor, .clicker, .menuBar, .about, .logOut])  // CLA-174, CLA-219
        #expect(s.deviceColor == .black)  // the default (Jason 15:33 JST 11-22)
        send(&s, .wheel(3), .select)
        #expect(s.deviceColor == .silver && s.top.screen == .settings)
        send(&s, .select)
        #expect(s.deviceColor == .black)
        s.deviceColor = .silver
        send(&s, .reset)
        #expect(s.deviceColor == .silver)  // a saved setting: a reset keeps it
    }

    /// Card BF, change 207, and card BS, change 294: About is one page of 3 wheel steps (card CC), one step
    /// a turn. It opens at the top, and the scroll bar shows from 0.3 s to 1.8 s, then for 1.5 s
    /// after each step.
    @Test func aboutScrollsThreeStepsOneATurn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aboutScrollsThreeStepsOneATurn") }

        var s = mainMenu()
        send(&s, .wheel(6), .select, .wheel(6))  // Settings, on the About row
        #expect(s.rows(for: s.top)[s.top.sel] == .about)
        send(&s, .select, now: 1000)
        #expect(s.top.screen == .about && s.top.off == 0 && s.aboutAt == 1000 && abs(s.scrollUntil - 1001.8) < 1e-9)
        var old = s
        send(&s, .wheel(3), now: 1010)
        #expect(s.top.off == 1 && s.scrollUntil == 1011.5 && wheelMoved(from: old, to: s))  // a fast turn moves one step
        #expect(AppState.aboutSteps == 3 && AppState.aboutStatusStep == 1 && AppState.aboutLicensesStep == 2)  // card CC
        for _ in 0..<6 { send(&s, .wheel(1)) }
        #expect(s.top.off == AppState.aboutSteps)  // the end of the page
        old = s
        send(&s, .wheel(1), now: 1020)
        #expect(s.top.off == 3 && s.scrollUntil < 1020 && !wheelMoved(from: old, to: s))  // no bar, no click
        send(&s, .wheel(-1))
        #expect(s.top.off == 2)
        send(&s, .menu)
        #expect(s.top.screen == .settings)
        send(&s, .select)
        #expect(s.top.off == 0)  // it opens at the top again
    }

    /// About at time 1000, on the top of the page.
    func openAbout(at now: Double = 1000) -> AppState {
        var s = mainMenu()
        send(&s, .wheel(6), .select, .wheel(6))  // Settings, on the About row
        send(&s, .select, now: now)
        return s
    }

    /// Card BF, change 210: the wave starts 0.35 s after About opens and lasts 1 s, with cuts
    /// in and out. Then the idle clock: think 4 s, stand 6.5 s, boba 10 s, stand 13 s and sleep
    /// 20 s after the wave, each a crossfade.
    @Test func aboutWavesOnOpenThenRunsTheIdleClock() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aboutWavesOnOpenThenRunsTheIdleClock") }

        let s = openAbout()
        let w = s.aboutWaveAt, end = w + 1
        #expect(abs(w - 1000.35) < 1e-9 && s.aboutIdleAt == 0)
        func pose(_ t: Double) -> AboutPoseNow { s.aboutPose(at: t) }
        #expect(pose(1000.2) == AboutPoseNow(pose: .stand, since: 1000, from: .stand, cut: true))
        #expect(pose(w) == AboutPoseNow(pose: .wave, since: w, from: .stand, cut: true))
        #expect(s.aboutWaving(at: 1001.3) && !s.aboutWaving(at: end))
        #expect(pose(end) == AboutPoseNow(pose: .stand, since: end, from: .wave, cut: true))
        #expect(pose(end + 4) == AboutPoseNow(pose: .think, since: end + 4, from: .stand, cut: false))
        #expect(pose(end + 6.5).pose == .stand && pose(end + 10).pose == .boba && pose(end + 13).pose == .stand)
        #expect(pose(1021.3).pose == .stand)
        #expect(pose(end + 20) == AboutPoseNow(pose: .sleep, since: end + 20, from: .stand, cut: false))
        #expect(pose(5000).pose == .sleep)  // it stays asleep
    }

    /// A turn restarts the idle clock but keeps the pose until the clock changes it. A turn while
    /// it waves does not restart the clock.
    @Test func anAboutTurnRestartsTheIdleClock() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAboutTurnRestartsTheIdleClock") }

        var s = openAbout()
        send(&s, .wheel(1), now: 1000.5)  // waving
        #expect(s.top.off == 1 && s.aboutIdleAt == 0)
        send(&s, .wheel(1), now: 1006)  // thinking since 1005.35
        #expect(s.top.off == 2 && s.aboutIdleAt == 1006)
        #expect(s.aboutPose(at: 1010.4) == AboutPoseNow(pose: .think, since: s.aboutWaveAt + 1 + 4, from: .stand, cut: false))
        #expect(s.aboutPose(at: 1012.5) == AboutPoseNow(pose: .stand, since: 1012.5, from: .think, cut: false))
        #expect(s.aboutPose(at: 1016).pose == .boba && s.aboutPose(at: 1026).pose == .sleep)
        send(&s, .wheel(-1), .wheel(-1), now: 1012)  // at the top, a turn up still restarts it
        #expect(s.top.off == 0 && s.aboutIdleAt == 1012 && s.aboutPose(at: 1031).pose == .stand)
    }

    /// Asleep, a turn wakes the capybara with a wave at once and does not scroll or click.
    @Test func anAboutTurnWakesASleepingCapybara() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAboutTurnWakesASleepingCapybara") }

        var s = openAbout()
        let old = s
        send(&s, .wheel(1), now: 1030)
        #expect(s.top.off == 0 && s.aboutWaveAt == 1030 && !wheelMoved(from: old, to: s))
        #expect(s.aboutPose(at: 1030.5).pose == .wave && s.aboutPose(at: 1031).pose == .stand)
        send(&s, .wheel(1), now: 1032)
        #expect(s.top.off == 1)
    }

    /// A press waves near the top, wakes a sleeping capybara anywhere, and does nothing while
    /// it waves. From step 3 a press opens Licenses (card BS, card BF.2).
    @Test func anAboutPressWavesOrWakes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAboutPressWavesOrWakes") }

        var s = openAbout()
        send(&s, .select, now: 1000.2)  // before the open wave: it waves now
        #expect(s.aboutWaveAt == 1000.2)
        send(&s, .select, now: 1000.8)  // waving
        #expect(s.aboutWaveAt == 1000.2)
        send(&s, .select, now: 1003)
        #expect(s.aboutWaveAt == 1003)
        send(&s, .wheel(1), .wheel(1), now: 1005)
        #expect(s.top.off == AppState.aboutLicensesStep)
        send(&s, .wheel(-1), .wheel(-1), .select, now: 1005.5)  // step 0: no Licenses, it waves
        #expect(s.top.screen == .about && s.aboutWaveAt == 1005.5)
        send(&s, .menu, .select, .select, now: 1006)  // About opens again at the top, and it waves
        #expect(s.top.screen == .about && s.aboutWaveAt == 1006)
        send(&s, .wheel(1), .wheel(1), .wheel(1), .wheel(1), now: 1010)
        send(&s, .select, now: 1040)  // asleep since 1030
        #expect(s.aboutWaveAt == 1040 && s.top.screen == .about)
    }

    /// Change 213: from step 2 (card CC) a press opens the Licenses list, one row a license. Back
    /// on About, the idle clock starts again from the pose it left, and About keeps its step.
    @Test func anAboutPressFromStep2OpensLicenses() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAboutPressFromStep2OpensLicenses") }

        var s = openAbout()
        send(&s, .wheel(1), .wheel(1), now: 1006)  // thinking since 1005.35
        send(&s, .select, now: 1007)
        #expect(s.top.screen == .licenses && s.top.sel == 0)
        #expect(s.rows(for: s.top) == License.all.indices.map { .license($0) })
        #expect(License.all.map(\.name) == [
            "MIT License", "Apache License 2.0", "Unicode License", "Zlib License", "BSD License", "Mozilla Public License 2.0",
        ])
        send(&s, .menu, now: 1100)
        #expect(s.top.screen == .about && s.top.off == AppState.aboutLicensesStep && s.aboutIdleAt == 1100)
        #expect(s.aboutPose(at: 1101).pose == .think)  // the pose it left, until the clock moves it
        #expect(s.aboutPose(at: 1106.5).pose == .stand && s.aboutPose(at: 1120).pose == .sleep)
    }

    /// A press at step 3 while it waves opens Licenses. Back on About it stands, not waves.
    @Test func licensesOpenedDuringTheWaveComeBackToStand() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) licensesOpenedDuringTheWaveComeBackToStand") }

        var s = openAbout()
        send(&s, .wheel(1), .wheel(1), .wheel(1), .select, now: 1000.6)  // waving
        #expect(s.top.screen == .licenses && s.aboutIdleHold.pose == .stand)
        send(&s, .menu, now: 1010)
        #expect(s.aboutPose(at: 1010.5).pose == .stand && s.aboutPose(at: 1014).pose == .think)
    }

    /// Change 213: a license row opens its text. The wheel moves it a line a step, quick steps
    /// more, up to the step where its last line is on the screen's last line.
    @Test func aLicenseTextScrollsToItsLastLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLicenseTextScrollsToItsLastLine") }

        var s = openAbout()
        send(&s, .wheel(1), .wheel(1), .wheel(1), .select, now: 1010)
        send(&s, .wheel(1), .select, now: 1011)
        #expect(s.top.screen == .license(1))
        let last = AppState.licenseSteps(1)
        #expect(last == License.all[1].lines.count + 2 - 14 && last > 0)
        var old = s
        send(&s, .wheel(1), now: 1020)
        #expect(s.top.off == 1 && s.scrollUntil == 1021.5 && wheelMoved(from: old, to: s))
        for i in 0..<400 { send(&s, .wheel(1), now: 2000 + Double(i) * 0.01) }
        #expect(s.top.off == last)
        old = s
        send(&s, .wheel(1), now: 3000)
        #expect(s.top.off == last && !wheelMoved(from: old, to: s))
        send(&s, .wheel(-1), now: 3010)
        #expect(s.top.off == last - 1)
        send(&s, .menu)
        #expect(s.top.screen == .licenses && s.top.sel == 1)
        #expect(License.all.allSatisfy { !$0.lines.isEmpty } && License.all[0].lines.contains { $0.contains("librespot-core") })
    }

    @Test func batteryChangedSetsTheBatteryAndAResetKeepsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) batteryChangedSetsTheBatteryAndAResetKeepsIt") }

        var s = mainMenu()
        #expect(s.battery == nil)  // not read yet, or a Mac with no battery
        let half = Battery(level: 0.5, charging: true, onPower: true)
        #expect(send(&s, .batteryChanged(half)).isEmpty)
        #expect(s.battery == half && !half.low)
        send(&s, .reset)
        #expect(s.battery == half)  // the Mac's battery does not change on a reset
        send(&s, .batteryChanged(nil))
        #expect(s.battery == nil)
        #expect(Battery(level: 0.19, charging: false, onPower: false).low)
        #expect(Battery(level: 1.3, charging: false, onPower: true).level == 1)  // kept in 0...1
    }

    @Test func selectTrackLoadsAndPlays() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) selectTrackLoadsAndPlays") }

        var s = mainMenu()
        send(&s, openFocus(1))
        send(&s, .wheel(3))
        let load: [Effect] = [.setShuffle(false), .setRepeat(.off), .load(trackID: "f3", context: "focus", autoplay: true, generation: 1)]
        #expect(send(&s, .select) == load)
        #expect(s.top.screen == .now && s.isPlaying && s.current == TrackRef(playlist: "focus", track: "f3"))
    }

    /// CLA-61, CLA-161: Play with nothing to resume does what Shuffle Songs does, and opens Now
    /// Playing with no toast. It always shuffles, also with Shuffle off.
    @Test func playWithNothingToResumeShufflesSongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playWithNothingToResumeShufflesSongs") }

        let shuffled: [Effect] = [.setShuffle(true), .setRepeat(.off), .load(trackID: "l0", context: "liked", autoplay: true, generation: 1)]
        // Shuffle off, Liked Songs not read yet: it loads, then shuffles, and Shuffle turns on.
        var s = mainMenu()
        #expect(!s.shuffle && send(&s, .play) == [.fetchTracks(token: 1, playlist: Playlist.likedSongsID)])
        #expect(s.top.screen == .tracks(playlist: Playlist.likedSongsID) && s.toast == "")
        #expect(send(&s, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks)) == shuffled)
        #expect(s.top.screen == .now && s.isPlaying && s.shuffle && s.current == TrackRef(playlist: "liked", track: "l0"))

        // Shuffle on, Liked Songs read: it shuffles at once.
        s = mainMenu()
        send(&s, .toggleShuffle, .wheel(4), .select, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks), .menu, .menu)
        #expect(s.top.screen == .main && s.current == nil && s.shuffle)
        #expect(send(&s, .play) == shuffled)
        #expect(s.top.screen == .now && s.isPlaying && s.toast == "")
        // Shuffle off, Liked Songs read: it still shuffles.
        s = mainMenu()
        send(&s, .wheel(4), .select, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks), .menu, .menu)
        #expect(!s.shuffle && send(&s, .play) == shuffled && s.shuffle)

        // A second Play while Liked Songs loads opens nothing more; the pending start stays.
        s = mainMenu()
        send(&s, .play)
        #expect(send(&s, .play) == [] && s.stack.count == 2 && s.shuffleToken == 1)
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks))
        #expect(s.top.screen == .now && s.stack.count == 2 && s.current?.track == "l0" && s.shuffle)
        // Play while Liked Songs loads from its own row: it shuffles when the read ends, and
        // Now Playing opens over the list the person opened, so MENU goes back to it.
        s = mainMenu()
        send(&s, .wheel(4), .select)
        #expect(send(&s, .play) == [] && s.stack.count == 2 && s.shuffleToken == 1)
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks))
        #expect(s.top.screen == .now && s.current?.track == "l0" && s.shuffle && s.stack.count == 3)
        send(&s, .menu)
        #expect(s.top.screen == .tracks(playlist: Playlist.likedSongsID))
        // Play while another list loads: nothing, quietly.
        s = mainMenu()
        send(&s, .wheel(1), .select)  // Playlists loads
        #expect(send(&s, .play) == [] && s.stack.count == 2 && s.shuffleToken == nil && s.toast == "")

        // No songs in Liked Songs: nothing plays, quietly.
        s = mainMenu()
        let none = Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: [])
        send(&s, .play, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: none.tracks))
        #expect(s.current == nil && s.top.screen == .tracks(playlist: Playlist.likedSongsID) && s.toast == "")

        // Offline: the usual toast, no read.
        s = mainMenu()
        send(&s, .offline(true))
        #expect(send(&s, .play) == [] && s.toast == "You’re offline right now")

        // A Play in the adopt window wins: the late .adopted is dropped.
        s = mainMenu()
        send(&s, .wheel(4), .select, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks), .menu, .play)
        send(&s, .adopted(track: "x9", playlist: nil, playing: true, position: 30, generation: 0))
        #expect(s.current == TrackRef(playlist: "liked", track: "l0"))

        // A loaded song only resumes or pauses.
        s = playing()
        #expect(send(&s, .play) == [.pause] && s.current?.playlist == "focus")

        // Not during setup or at login.
        s = afterSetup()
        #expect(send(&s, .play) == [] && s.current == nil)
    }

    /// Jason 12-09: Shuffle Songs or Play on a list not read yet ends like a list that was read:
    /// Now Playing takes the loading frame's place, so MENU goes back to the main menu.
    @Test func aShuffleThatWaitedForItsReadGoesBackToTheMainMenu() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aShuffleThatWaitedForItsReadGoesBackToTheMainMenu") }

        // Play with nothing to resume, list not read yet.
        var s = mainMenu()
        send(&s, .play, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks))
        #expect(s.top.screen == .now && s.stack.count == 2)
        send(&s, .menu)
        #expect(s.top.screen == .main && s.stack.count == 1)
        // The Shuffle Songs row, list not read yet.
        s = mainMenu()
        send(&s, .wheel(5), .select, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks))
        #expect(s.top.screen == .now && s.stack.count == 2)
        send(&s, .menu)
        #expect(s.top.screen == .main && s.rows(for: s.top)[s.top.sel] == .shuffleSongs)
        // List already read: the same.
        send(&s, .select)
        #expect(s.top.screen == .now && s.stack.count == 2)
        send(&s, .menu)
        #expect(s.top.screen == .main)
        // An empty list stays on screen: nothing plays.
        s = mainMenu()
        send(&s, .wheel(5), .select, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: []))
        #expect(s.current == nil && s.top.screen == .tracks(playlist: Playlist.likedSongsID) && s.stack.count == 2)
        // A read that fails stays on screen with its error.
        s = mainMenu()
        send(&s, .wheel(5), .select, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: nil))
        #expect(s.top.error && s.top.screen == .tracks(playlist: Playlist.likedSongsID) && s.stack.count == 2)
    }

    @Test func shuffleSongsLoadsLikedSongsFirst() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) shuffleSongsLoadsLikedSongsFirst") }

        var s = mainMenu()  // fresh sign-in: nothing read yet
        #expect(send(&s, .wheel(5), .select) == [.fetchTracks(token: 1, playlist: Playlist.likedSongsID)])
        #expect(s.top.screen == .tracks(playlist: Playlist.likedSongsID) && s.top.loading)
        let load: [Effect] = [.setShuffle(true), .setRepeat(.off), .load(trackID: "l0", context: "liked", autoplay: true, generation: 1)]
        #expect(send(&s, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks)) == load)
        #expect(s.top.screen == .now && s.shuffle && s.shuffleToken == nil)
        send(&s, .menu)  // back to Shuffle Songs, one row lower under Now Playing
        #expect(s.rows(for: s.top)[s.top.sel] == .shuffleSongs)
        // Liked Songs is read now, so the next shuffle starts at once.
        #expect(send(&s, .select).contains(.load(trackID: "l0", context: "liked", autoplay: true, generation: 2)))

        s = mainMenu()
        send(&s, .wheel(5), .select, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: nil))  // read fails
        #expect(s.top.error)
        send(&s, .select, .tracksLoaded(token: 2, playlist: Playlist.likedSongsID, tracks: liked.tracks))  // retry succeeds and still shuffles
        #expect(s.top.screen == .now && s.shuffle && s.current?.track == "l0")
    }

    @Test func selectOnErrorRetriesWithNewToken() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) selectOnErrorRetriesWithNewToken") }

        var s = mainMenu()
        #expect(send(&s, .wheel(1), .select) == [.fetchPlaylists(token: 1)])
        send(&s, .playlistsLoaded(token: 1, playlists: nil))
        #expect(s.top.error && !s.playlistsLoaded)
        #expect(send(&s, .select) == [.fetchPlaylists(token: 2)])
        #expect(s.top.loading && !s.top.error && s.top.token == 2)
        send(&s, .playlistsLoaded(token: 2, playlists: [focusInfo]), .select)
        send(&s, .tracksLoaded(token: 3, playlist: "focus", tracks: nil))
        #expect(send(&s, .select) == [.fetchTracks(token: 4, playlist: "focus")])
    }

    @Test func menuPopsButNotFromRoot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) menuPopsButNotFromRoot") }

        var s = afterSetup()
        send(&s, .menu)
        #expect(s.stack.count == 1)

        s = playing()
        send(&s, .select, .menu)  // leave scrub first
        #expect(s.top.screen == .now && s.nowMode == .volume)
        send(&s, .menu)
        #expect(s.top.screen == .tracks(playlist: "focus"))
    }

    @Test func playTogglesAndBlocksResumeOffline() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playTogglesAndBlocksResumeOffline") }

        var s = playing()
        #expect(send(&s, .play) == [.pause] && !s.isPlaying)
        send(&s, .offline(true))
        #expect(send(&s, .play) == [] && s.toast == "You’re offline right now")
    }

    @Test func nextAndPrevSkipInTheEngine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nextAndPrevSkipInTheEngine") }

        var s = playing(6)
        #expect(send(&s, .next) == [.next(generation: 2)] && s.current?.track == "f6")  // moves on `.trackChanged`
        send(&s, .position(130, generation: 1))  // from before the skip
        send(&s, .trackChanged("f7", playing: true, generation: 2))
        #expect(s.current?.track == "f7" && s.t == 0)
        #expect(send(&s, .prev) == [.prev(generation: 3)])
        s.repeatMode = .all; s.shuffle = true
        #expect(send(&s, .next) == [.next(generation: 4)])  // the engine applies shuffle and repeat
        s = playing(3)
        send(&s, .offline(true))
        #expect(send(&s, .next, .prev) == [] && s.current?.track == "f3" && s.toast == "You’re offline right now")
    }

    @Test func shuffleAndRepeatSettingsGoToEngine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) shuffleAndRepeatSettingsGoToEngine") }

        var s = mainMenu()
        send(&s, .wheel(6), .select, .wheel(1))  // Settings, on the Shuffle row
        #expect(send(&s, .select) == [.setShuffle(true)])
        #expect(send(&s, .wheel(1), .select) == [.setRepeat(.all)])
        #expect(send(&s, .select) == [.setRepeat(.one)])
        #expect(send(&s, .select) == [.setRepeat(.off)])
    }

    @Test func centerStepsThroughTheNowPlayingSliders() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) centerStepsThroughTheNowPlayingSliders") }

        var s = playing()
        send(&s, .select)
        #expect(s.nowMode == .scrub && s.overlayUntil == 106)
        send(&s, .select)
        #expect(s.nowMode == .shuffle)
        #expect(send(&s, .wheel(1)) == [.setShuffle(true)] && s.shuffle)
        #expect(send(&s, .wheel(2)) == [])  // already at Songs
        #expect(send(&s, .wheel(-1)) == [.setShuffle(false)] && !s.shuffle)
        send(&s, .select)
        #expect(s.nowMode == .repeatMode)
        #expect(send(&s, .wheel(1)) == [.setRepeat(.one)])  // the slider goes Off, One, All
        #expect(send(&s, .wheel(3)) == [.setRepeat(.all)])  // one stop for each step
        #expect(send(&s, .wheel(1)) == [])
        #expect(send(&s, .wheel(-1)) == [.setRepeat(.one)])
        send(&s, .select)
        #expect(s.nowMode == .volume && s.overlayUntil == 101.5)  // the volume bar shows briefly
    }

    @Test func slidersGoBackToTheProgressBarAfterSixSeconds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) slidersGoBackToTheProgressBarAfterSixSeconds") }

        var s = playing()
        send(&s, .select, .select)  // the shuffle slider, until 106
        send(&s, .tick, now: 105)
        #expect(s.nowMode == .shuffle)
        send(&s, .wheel(1), now: 105)  // a turn starts the 6 seconds again
        send(&s, .tick, now: 110)
        #expect(s.nowMode == .shuffle && s.overlayUntil == 111)
        send(&s, .tick, now: 111.5)
        #expect(s.nowMode == .volume && s.overlayUntil == 0)
        send(&s, .select, .select, .select, .menu)  // MENU leaves the repeat slider at once
        #expect(s.nowMode == .volume && s.overlayUntil == 0 && s.top.screen == .now)
    }

    @Test func shuffleAndRepeatKeysWorkOnEveryScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) shuffleAndRepeatKeysWorkOnEveryScreen") }

        var s = mainMenu()
        #expect(send(&s, .toggleShuffle) == [.setShuffle(true)] && s.shuffle)
        #expect(send(&s, .cycleRepeat) == [.setRepeat(.all)])
        #expect(send(&s, .cycleRepeat) == [.setRepeat(.one)])
        #expect(send(&s, .cycleRepeat) == [.setRepeat(.off)])
        s = playing()
        #expect(send(&s, .toggleShuffle) == [.setShuffle(true)] && s.top.screen == .now)
    }

    @Test func fastWheelStepsMoveMoreRows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) fastWheelStepsMoveMoreRows") }

        var speed = WheelSpeed()
        let quick = (0..<16).map { speed.rows(at: Double($0) * 0.1) }
        #expect(quick == [1, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 4])
        #expect(speed.rows(at: 10) == 1)  // a pause ends the streak

        var s = mainMenu()
        send(&s, openFocus(1))
        for i in 0..<6 { send(&s, .wheel(1), now: 200 + Double(i) * 0.05) }
        #expect(s.top.sel == 7)  // five steps of 1, then one of 2
        s = playing()
        for i in 0..<8 { send(&s, .wheel(1), now: 200 + Double(i) * 0.05) }
        #expect(s.volume == 100)  // 60 + 8 x 5: on Now Playing each step stays one step
    }

    /// #1186: the Now Playing Bar is gone. A song plays, and every list keeps all its rows, also
    /// with an old saved "true" for the setting.
    @Test func listsKeepAllTheirRowsWhileASongPlays() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) listsKeepAllTheirRowsWhileASongPlays") }

        let old = FakeSettings(), plain = FakeSettings()
        old.values = ["settings.nowPlayingBar": "true", "setup.done": "true"]
        plain.values = ["setup.done": "true"]
        #expect(Settings(from: old) == Settings(from: plain))  // the old key changes nothing
        var s = playing()
        #expect(s.shownRows == 9)  // Now Playing
        send(&s, .menu)
        #expect(s.shownRows == 5)  // five taller song rows fill the screen
        send(&s, .menu)
        #expect(s.shownRows == 9)  // Playlists
        send(&s, .menu)
        #expect(s.shownRows == 9)  // the main menu
        send(&s, .wheel(10), .select)
        #expect(s.top.screen == .settings && s.shownRows == 9)
    }

    /// Card AN.1 (CLA-43, 346): the Menu Bar row comes after Clicker (CLA-174), is On by default,
    /// and a press flips it. It changes nothing else.
    @Test func menuBarRowTurnsTheIconOnAndOff() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) menuBarRowTurnsTheIconOnAndOff") }

        var s = mainMenu()
        #expect(s.menuBar)
        send(&s, .wheel(6), .select, .wheel(5))  // Settings, on the Menu Bar row
        #expect(s.rows(for: s.top)[s.top.sel] == .menuBar)
        let fx = send(&s, .select)
        #expect(!s.menuBar && s.top.screen == .settings && fx.isEmpty)
        send(&s, .select)
        #expect(s.menuBar)  // a click loop
    }

    /// Card AN.1 (344, 348): a click on the icon hides a shown myPod and shows a hidden one.
    /// During the first setup it only shows: setup always shows in the window.
    @Test func menuBarClickShowsOrHidesTheWindow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) menuBarClickShowsOrHidesTheWindow") }

        var s = mainMenu()
        #expect(send(&s, .menuBarClick(shown: true)) == [.hideWindow])
        #expect(send(&s, .menuBarClick(shown: false)) == [.showWindow])
        #expect(s.stack == mainMenu().stack && s.isPlaying == mainMenu().isPlaying)  // the screens and the music stay
        s.setupDone = false
        #expect(send(&s, .menuBarClick(shown: true)) == [.showWindow])
        #expect(send(&s, .menuBarClick(shown: false)) == [.showWindow])
    }

    /// ⌘W (Jason OK 15:49 JST 11-22): it hides myPod as an icon click on a shown myPod does, and
    /// the screens and the music stay. During the first setup it does nothing.
    @Test func closeWindowHidesTheWindowAfterSetup() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) closeWindowHidesTheWindowAfterSetup") }

        var s = mainMenu()
        #expect(send(&s, .closeWindow) == [.hideWindow])
        #expect(s.stack == mainMenu().stack && s.isPlaying == mainMenu().isPlaying)
        s.setupDone = false
        #expect(!send(&s, .closeWindow).contains(.hideWindow))
    }

    /// Card AN.1 (348): opening Settings or a list does not show a hidden myPod. The notices
    /// Activate and the pay screen do: see `BetaTests`, `NewBetaTests`, `ActivationTests` and `FreeSongsTests`.
    @Test func otherScreensDoNotShowTheWindow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) otherScreensDoNotShowTheWindow") }

        var s = mainMenu()
        #expect(!send(&s, .wheel(6), .select, .menu, .wheel(-5), .select).contains(.showWindow))
        #expect(showsWindow == [.betaSoon, .betaEnded, .betaNew, .activate, .pay])  // paid flow: the pay screen
    }

    @Test func prevRestartsAfterThreeSecondsElseGoesBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) prevRestartsAfterThreeSecondsElseGoesBack") }

        var s = playing(2)
        send(&s, .position(5, generation: 1))
        #expect(send(&s, .prev) == [.seek(0, generation: 2)] && s.current?.track == "f2")
        #expect(send(&s, .trackEnded(generation: 1)) == [])  // queued before the restart
        #expect(send(&s, .prev) == [.prev(generation: 3)] && s.current?.track == "f2")
    }

    @Test func theScrollBarShowsAfterAStepOrAScreenChange() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theScrollBarShowsAfterAStepOrAScreenChange") }

        var s = mainMenu()
        send(&s, .tick, now: 102)
        #expect(s.scrollUntil == 0)
        send(&s, .wheel(3))
        #expect(s.scrollUntil == 100 + scrollBarTime)
        send(&s, .tick, now: 101)
        #expect(s.scrollUntil == 101.5)  // still showing
        send(&s, .tick, now: 102)
        #expect(s.scrollUntil == 0)
        send(&s, .select, now: 200)  // Liked Songs opens, and loads first: no list yet
        #expect(s.top.loading && s.scrollUntil == 0)
        send(&s, .tracksLoaded(token: s.top.token, playlist: Playlist.likedSongsID, tracks: liked.tracks), now: 203)
        #expect(s.scrollUntil == 204.5)  // the list shows
        send(&s, .tick, now: 205)
        send(&s, .menu, now: 300)  // back to the main menu
        #expect(s.scrollUntil == 301.5)
        s = playing()
        send(&s, .tick, now: 200)
        send(&s, .wheel(1), now: 300)  // volume on Now Playing: no scroll bar
        #expect(s.scrollUntil == 0)
    }

    /// 20 Liked Songs on 10 albums, and 12 Focus tracks, each on its own album.
    static let likedCovers = Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: (0..<20).map {
        Track(id: "l\($0)", title: "", artist: "x", duration: 30, coverID: "lc\($0 / 2)")
    })
    static let focusCovers = Playlist(id: "focus", name: "Focus", tracks: (0..<12).map {
        Track(id: "f\($0)", title: "", artist: "x", duration: 30, coverID: "fc\($0)")
    })

    @Test func theMainMenuCoversAreRandomAlbumsEachOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMainMenuCoversAreRandomAlbumsEachOnce") }

        var s = mainMenu()
        #expect(s.mainArt.isEmpty)
        s.library = library  // no covers in these lists
        s.refreshArt()
        #expect(s.mainArt.isEmpty)
        s.library = [Self.likedCovers, Self.focusCovers]
        s.refreshArt()  // the Playlists row, before any playlist is read: Liked Songs
        let art = s.mainArt
        #expect(art.count == mainArtCount && art.allSatisfy { $0.id.hasPrefix("l") })
        #expect(Set(art.compactMap(\.coverID)).count == art.count)  // each album once
        s.refreshArt()
        #expect(s.mainArt == art)  // the same each time
        s.artSeed = 12345
        s.refreshArt()
        #expect(s.mainArt != art)  // another seed, another order
    }

    @Test func theMainMenuCoversFollowTheSelectedRow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMainMenuCoversFollowTheSelectedRow") }

        var s = playing(3)
        s.library = [Self.likedCovers, Self.focusCovers]
        s.loadedTracks = ["focus"]
        let e = Dependencies(now: { 100 }, random: { _ in 777 })
        for _ in 0..<3 { reduceDeep(&s, .menu, e) }  // Now Playing, Focus, Playlists, then the main menu
        #expect(s.top.screen == .main && s.artSeed == 777 && s.artRow == s.mainRow)  // new random covers
        s.top.sel = 0; s.artRow = .nowPlaying; s.refreshArt()
        #expect(s.mainArt.map(\.id) == ["f3"])  // Now Playing: the playing cover only
        send(&s, .wheel(2), now: 200)  // past Cover Flow to Playlists
        #expect(s.mainArt.map(\.id) == ["f3"] && s.artUntil == 200 + artDelay)  // not yet
        send(&s, .wheel(1), .wheel(1), now: 200.2)  // Artists, Albums: a fast scroll waits again
        send(&s, .tick, now: 200.4)
        #expect(s.mainArt.map(\.id) == ["f3"])
        send(&s, .tick, now: 200.6)
        #expect(s.artRow == .albums && s.artUntil == 0)
        #expect(s.mainArt.count == mainArtCount && s.mainArt.allSatisfy { $0.id.hasPrefix("l") })
        send(&s, .wheel(-1), .wheel(-1), now: 300)
        send(&s, .tick, now: 301)
        #expect(s.artRow == .playlists && s.mainArt.allSatisfy { $0.id.hasPrefix("f") })  // read playlists

        // A track from outside the library: its cover shows when its read comes back.
        s.current = TrackRef(playlist: "radio", track: "zz")
        s.artRow = .nowPlaying; s.refreshArt()
        #expect(s.mainArt.isEmpty)
        s.trackReads.insert("zz")  // the read was asked for
        send(&s, .trackRead("zz", Track(id: "zz", title: "", artist: "x", duration: 30, coverID: "zc")), now: 302)
        #expect(s.mainArt.map(\.id) == ["zz"])
    }

    @Test func thePlaylistsCoversFollowTheSelectedPlaylist() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlaylistsCoversFollowTheSelectedPlaylist") }

        var s = mainMenu()
        let mix = Playlist(id: "mix", name: "Mix", tracks: [], trackCount: 12)
        send(&s, .wheel(1), .select, .playlistsLoaded(token: 1, playlists: [focusInfo, mix]), now: 200)
        #expect(s.top.screen == .playlists && s.halfRow == .playlist("focus"))
        let shown = Self.likedCovers.tracks
        s.mainArt = shown  // the main menu's covers
        #expect(s.artUntil == 200 + artDelay)
        #expect(send(&s, .tick, now: 200.2).isEmpty)  // not yet
        let focusRead = send(&s, .tick, now: 200.4)
        #expect(focusRead == [.readArtTracks(token: s.artTok, playlist: "focus")])
        #expect(s.artRow == .playlist("focus") && s.mainArt == shown)  // the covers stay while it loads
        #expect(send(&s, .tick, now: 201).isEmpty)  // read once
        send(&s, .artTracksRead(token: s.artTok, playlist: "focus", tracks: nil), now: 202)  // the read failed
        #expect(s.mainArt == shown && !s.loadedTracks.contains("focus") && s.artReads["focus"] == nil)
        #expect(send(&s, .tick, now: 203).isEmpty)  // not read again on each tick

        send(&s, .wheel(1), now: 210)  // Mix
        #expect(s.mainArt == shown)
        let mixRead = send(&s, .tick, now: 210.4)
        #expect(mixRead == [.readArtTracks(token: s.artTok, playlist: "mix")])
        send(&s, .artTracksRead(token: s.artTok, playlist: "mix", tracks: Self.focusCovers.tracks), now: 211)
        #expect(s.loadedTracks.contains("mix") && s.readAt["mix"] == 211)
        let mixArt = s.mainArt
        #expect(mixArt.count == mainArtCount && mixArt.allSatisfy { $0.coverID?.hasPrefix("fc") == true })

        send(&s, .wheel(-1), now: 220)  // Focus again: its failed read is tried again
        let againRead = send(&s, .tick, now: 220.4)
        #expect(againRead == [.readArtTracks(token: s.artTok, playlist: "focus")])
        #expect(s.mainArt == mixArt)
        send(&s, .wheel(1), now: 230)  // Mix again: from memory, with no read
        #expect(send(&s, .tick, now: 230.4).isEmpty && s.mainArt == mixArt)
        send(&s, .select, now: 231)  // and it opens with no read
        #expect(s.top.screen == .tracks(playlist: "mix") && !s.top.loading)

        // Offline, nothing is read.
        send(&s, .menu, now: 240)
        s.offline = true
        send(&s, .wheel(-1), now: 241)
        s.artReads = [:]
        #expect(send(&s, .tick, now: 241.4).isEmpty && s.artRow == .playlist("focus"))
        let onlineRead = send(&s, .offline(false), now: 242)
        #expect(onlineRead.contains(.readArtTracks(token: s.artTok, playlist: "focus")))  // online again
    }

    /// At first open, nothing has read Liked Songs into the state yet, so the main menu reads it
    /// for its covers. The Playlists list keeps one row per playlist.
    @Test func theMainMenuReadsLikedSongsForItsCoversAtFirstOpen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMainMenuReadsLikedSongsForItsCoversAtFirstOpen") }

        var s = afterSetup()
        #expect(send(&s, .launch, .restored(token: 1, ok: true)).last == .readArtTracks(token: 1, playlist: Playlist.likedSongsID))
        #expect(s.artRow == .coverFlow && s.mainArt.isEmpty)
        #expect(send(&s, .wheel(4), .tick, now: 101).isEmpty)  // Liked Songs: the read already runs
        send(&s, .artTracksRead(token: 1, playlist: Playlist.likedSongsID, tracks: Self.likedCovers.tracks), now: 102)
        #expect(s.loadedTracks == [Playlist.likedSongsID] && s.library.map(\.id) == [Playlist.likedSongsID])
        #expect(s.mainArt.count == mainArtCount && s.mainArt.allSatisfy { $0.id.hasPrefix("l") })
        send(&s, .select, now: 103)  // Liked Songs opens with no read
        #expect(s.top.screen == .tracks(playlist: Playlist.likedSongsID) && !s.top.loading)
        send(&s, .menu, .wheel(-3), .select, .playlistsLoaded(token: s.tok + 1, playlists: [focusInfo]), now: 104)
        #expect(s.library.map(\.id) == [Playlist.likedSongsID, "focus"] && s.rows(for: s.top) == [.playlist("focus")])
        #expect(s.tracks(in: Playlist.likedSongsID) == Self.likedCovers.tracks)  // the list load keeps the read
        // Offline at first open, nothing is read.
        s = afterSetup()
        send(&s, .offline(true))
        send(&s, .launch, .restored(token: 1, ok: true))
        #expect(s.artReads.isEmpty)
    }

    /// A cover read from before a logout or reset must not end the new session's read,
    /// and must not put the old account's tracks in the new session.
    @Test func aCoverReadFromBeforeALogoutIsIgnored() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverReadFromBeforeALogoutIsIgnored") }

        var s = afterSetup()
        #expect(send(&s, .launch, .restored(token: 1, ok: true)).last == .readArtTracks(token: 1, playlist: Playlist.likedSongsID))
        send(&s, .expire, .select, .authDone(token: s.authAttempt + 1, ok: true), .select)  // log in again while read 1 runs
        #expect(s.top.screen == .main && s.artReads == [Playlist.likedSongsID: 2])
        send(&s, .artTracksRead(token: 1, playlist: Playlist.likedSongsID, tracks: nil), now: 102)  // late, from the old session
        send(&s, .artTracksRead(token: 1, playlist: Playlist.likedSongsID, tracks: Self.focusCovers.tracks), now: 102)
        #expect(s.artReads == [Playlist.likedSongsID: 2] && s.library.isEmpty && s.loadedTracks.isEmpty)
        send(&s, .artTracksRead(token: 2, playlist: Playlist.likedSongsID, tracks: Self.likedCovers.tracks), now: 103)
        #expect(s.artReads.isEmpty && s.tracks(in: Playlist.likedSongsID) == Self.likedCovers.tracks)
        #expect(s.mainArt.allSatisfy { $0.id.hasPrefix("l") } && !s.mainArt.isEmpty)
        send(&s, .reset)  // a reset keeps the counter, so read 2 is stale after it
        #expect(s.artTok == 2)
    }

    @Test func screenChangesSlideInFromTheRightOrTheLeft() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) screenChangesSlideInFromTheRightOrTheLeft") }

        var s = afterSetup()
        send(&s, .select)  // the login wait opens
        #expect(s.navSeq == 1 && s.navForward)
        send(&s, .authDone(token: 1, ok: true))  // "You’re in" replaces the login: still forward
        #expect(s.navSeq == 2 && s.navForward)
        send(&s, .select)  // the main menu replaces it: forward
        #expect(s.navSeq == 3 && s.navForward)
        send(&s, .wheel(3))  // no screen change
        #expect(s.navSeq == 3)
        send(&s, .select)  // Liked Songs opens
        #expect(s.navSeq == 4 && s.navForward)
        send(&s, .menu)  // back
        #expect(s.navSeq == 5 && !s.navForward)
        send(&s, .reset)
        #expect(s.navSeq == 5)  // the same screen identity, so no slide
    }

    @Test func onlyMovesBetweenAHalfScreenAndAFullOnePushTheWholeScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyMovesBetweenAHalfScreenAndAFullOnePushTheWholeScreen") }

        var s = mainMenu()
        func move(_ actions: Action...) -> Int {  // how many whole-screen pushes the moves made
            let seq = s.wholeSeq
            send(&s, actions)
            return s.wholeSeq - seq
        }
        // Selects a row directly: quick wheel steps move more than one row.
        func pick(_ row: Row) { s.top.sel = s.rows(for: s.top).firstIndex(of: row) ?? -1 }
        // Half to half, and full to full: only the content.
        pick(.playlists)
        #expect(move(.select, .playlistsLoaded(token: 1, playlists: [focusInfo])) == 0)  // main to Playlists
        #expect(s.top.screen == .playlists)
        #expect(move(.select, .tracksLoaded(token: 2, playlist: "focus", tracks: focus.tracks)) == 1)  // to a playlist: push
        #expect(move(.select) == 0 && s.top.screen == .now)  // a track to Now Playing
        #expect(move(.menu) == 0)
        #expect(move(.menu) == 1 && s.top.screen == .playlists)  // back to Playlists: push
        #expect(move(.menu) == 0 && s.top.screen == .main)
        // The main menu to a full screen and back: push both ways.
        pick(.settings)
        #expect(move(.select) == 1 && s.top.screen == .settings)
        #expect(move(.menu) == 1)
        pick(.likedSongs)
        #expect(move(.select) == 1 && s.top.screen == .tracks(playlist: Playlist.likedSongsID))
        #expect(move(.menu) == 1)
        pick(.nowPlaying)
        #expect(move(.select) == 1 && s.top.screen == .now)
        #expect(move(.menu) == 1)
    }

    /// CLA-375 part 2 (build 150, three fast Backs): the whole screen keeps the move it came in
    /// with while later half-to-half moves run, and a reset keeps it, as `navSeq`.
    @Test func theWholeScreenKeepsTheMoveItCameWith() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWholeScreenKeepsTheMoveItCameWith") }

        var s = mainMenu()
        s.top.sel = s.rows(for: s.top).firstIndex(of: .playlists) ?? -1
        send(&s, .select, .playlistsLoaded(token: 1, playlists: [focusInfo]))  // main to Playlists: half to half
        send(&s, .select, .tracksLoaded(token: 2, playlist: "focus", tracks: focus.tracks))  // to the list: whole
        #expect(s.wholeCame == s.navSeq)
        send(&s, .menu)  // back to Playlists: whole (pop seq 5 in the log)
        let came = s.navSeq
        #expect(s.wholeCame == came && s.top.screen == .playlists)
        send(&s, .menu)  // back to the main menu: half to half (pop seq 6), the same whole screen
        #expect(s.top.screen == .main && s.navSeq == came + 1 && s.wholeCame == came)
        send(&s, .reset)
        #expect(s.wholeCame == came)
    }

    @Test func tickExpiresToastAndOverlay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tickExpiresToastAndOverlay") }

        var s = playing()
        s.toast = "hi"; s.toastUntil = 101; s.overlayUntil = 101
        send(&s, .tick)
        #expect(s.toast == "hi" && s.t == 0)  // tick no longer moves playback
        send(&s, .tick, now: 102)
        #expect(s.toast == "" && s.overlayUntil == 0)
    }

    @Test func positionAndTrackEndedComeFromEngine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) positionAndTrackEndedComeFromEngine") }

        var s = playing()
        send(&s, .position(12.5, generation: 1))
        #expect(s.t == 12.5)
        #expect(send(&s, .position(20, generation: 0)) == [] && s.t == 12.5)  // from an earlier load
        #expect(send(&s, .trackEnded(generation: 0)) == [] && s.isPlaying)
        #expect(send(&s, .trackEnded(generation: 1)) == [])  // the engine stopped at the end of the context
        #expect(!s.isPlaying && s.t == 0 && s.current?.track == "f0")
        #expect(send(&s, .trackEnded(generation: 1)) == [] && !s.isPlaying)
    }

    /// A fast scrub: the engine still reports the position of an earlier seek, with the new generation.
    @Test func positionFromAnEarlierSeekIsIgnoredForAShortTime() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) positionFromAnEarlierSeekIsIgnoredForAShortTime") }

        var s = playing()
        send(&s, .select, .wheel(1), .wheel(1), .wheel(1))  // scrub to 5, 10, then 15
        #expect(s.t == 15 && s.playGen == 4)
        send(&s, .position(5, generation: 4), now: 100.2)  // from the seek to 5
        #expect(s.t == 15)
        #expect(send(&s, .wheel(1), now: 100.3) == [.seek(20, generation: 5)])  // the next step starts from 15
        send(&s, .position(19.8, generation: 5), now: 100.5)  // near the target: taken
        #expect(s.t == 19.8)
        send(&s, .position(25, generation: 5), now: 103.4)  // 3 s after the seek: any position is taken
        #expect(s.t == 25)
        send(&s, .wheel(-1), now: 104)  // seek to 20
        send(&s, .position(60, generation: 6), now: 104.1)
        #expect(s.t == 20)
        send(&s, .position(22.5, generation: 6), now: 104.5)  // 2 s plus the time since the seek: still taken
        #expect(s.t == 22.5)
    }

    /// A position from a later load or skip is not held back by an earlier seek.
    @Test func seekFilterAppliesOnlyToItsOwnGeneration() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) seekFilterAppliesOnlyToItsOwnGeneration") }

        var s = playing()
        send(&s, .select, .wheel(2))  // seek to 10, generation 2
        send(&s, .next)  // generation 3
        send(&s, .position(0.5, generation: 3), now: 100.1)
        #expect(s.t == 0.5)

        s = playing()
        send(&s, .select, .wheel(5))  // seek to 25, near the end of the track
        send(&s, .trackChanged("f1", playing: true, generation: 2), .position(0.4, generation: 2), now: 100.5)
        #expect(s.current?.track == "f1" && s.t == 0.4)  // the next track's position is taken

        s = playing()
        s.repeatMode = .one
        send(&s, .select, .wheel(6))  // seek to 29, the end of the 30 s track
        send(&s, .position(0.3, generation: 2), now: 100.5)  // Repeat One wrapped to the start
        #expect(s.current?.track == "f0" && s.t == 0.3)
        s.repeatMode = .off
        send(&s, .wheel(4), now: 101)  // seek to about 20: not near the end
        send(&s, .position(0.3, generation: 3), now: 101.2)
        #expect(s.t > 20)  // an old position, so ignored
    }

    @Test func trackChangedMovesCurrentWithoutLoading() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) trackChangedMovesCurrentWithoutLoading") }

        var s = playing()
        send(&s, .position(12.5, generation: 1))
        #expect(send(&s, .trackChanged("f1", playing: true, generation: 1)) == [])
        #expect(s.current == TrackRef(playlist: "focus", track: "f1") && s.t == 0 && s.isPlaying)
        send(&s, .trackChanged("f5", playing: false, generation: 0))  // from an earlier load
        #expect(s.current?.track == "f1" && s.isPlaying)
        send(&s, .trackChanged("zz", playing: false, generation: 1))  // not in our copy of the playlist
        #expect(s.current == TrackRef(playlist: "focus", track: "zz") && s.track(s.current!) == nil && !s.isPlaying)
        #expect(send(&s, .select, .wheel(1)) == [.seek(5, generation: 2)])  // scrub with no known duration
        s = playing()
        send(&s, .trackEnded(generation: 1))
        send(&s, .next, .trackChanged("f1", playing: true, generation: 2))  // Next after the end plays again
        #expect(s.isPlaying && s.current?.track == "f1")
        s = mainMenu()
        #expect(send(&s, .trackChanged("f1", playing: true, generation: 0)) == [] && s.current == nil)
    }

    @Test func trackChangedReadsAnUnknownTrackOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) trackChangedReadsAnUnknownTrackOnce") }

        var s = playing()
        let radio = "spotify:track:radio"
        #expect(send(&s, .trackChanged("f1", playing: true, generation: 1)) == [])  // in the list
        #expect(send(&s, .trackChanged("zz", playing: true, generation: 1)) == [])  // not a track URI
        #expect(send(&s, .trackChanged(radio, playing: true, generation: 1)) == [.readTrack(radio)])
        #expect(send(&s, .trackChanged("f1", playing: true, generation: 1), .trackChanged(radio, playing: true, generation: 1)) == [])  // in flight
        send(&s, .trackRead(radio, nil))  // failed
        #expect(send(&s, .trackChanged("f2", playing: true, generation: 1), .trackChanged(radio, playing: true, generation: 1)) == [])  // no retry
        #expect(s.track(s.current!) == nil)
    }

    /// CLA-170: an adopted Spotify play (no list of ours). After Next, Now Playing keeps the
    /// earlier song's words while the new song is read, not the service name.
    @Test func theEarlierSongsWordsWaitForTheRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theEarlierSongsWordsWaitForTheRead") }

        var s = mainMenu()
        let a = Track(id: "spotify:track:a", title: "Song A", artist: "Band A", duration: 200)
        let b = Track(id: "spotify:track:b", title: "Song B", artist: "Band B", duration: 200)
        let c = "spotify:track:c", d = "spotify:track:d"
        send(&s, .adopted(track: a.id, playlist: nil, playing: true, position: 3, generation: 0))
        #expect(s.waitingWords(s.current!) == NowWords(title: "", artist: ""))  // pending, no earlier song
        send(&s, .trackRead(a.id, a))
        #expect(s.waitingWords(s.current!) == nil && s.track(s.current!) == a)  // arrived
        send(&s, .trackChanged(b.id, playing: true, generation: 0))
        #expect(s.waitingWords(s.current!) == NowWords(title: "Song A", artist: "Band A"))  // pending
        send(&s, .trackChanged(c, playing: true, generation: 0))  // a fast second Next
        #expect(s.waitingWords(s.current!) == NowWords(title: "Song A", artist: "Band A"))
        send(&s, .trackRead(b.id, b))  // the first read answers late
        #expect(s.waitingWords(s.current!) == NowWords(title: "Song A", artist: "Band A"))
        send(&s, .trackRead(c, nil))  // failed: the service name shows, as before
        #expect(s.waitingWords(s.current!) == nil && s.track(s.current!) == nil)
        send(&s, .trackChanged(b.id, playing: true, generation: 0), .trackChanged(d, playing: true, generation: 0))
        #expect(s.waitingWords(s.current!) == NowWords(title: "Song B", artist: "Band B"))
        send(&s, .tick, now: 102.9)
        #expect(s.waitingWords(s.current!) != nil && !s.readOverdue(at: 102.9) && s.readOverdue(at: 103))
        send(&s, .tick, now: 103)  // no answer in `readWait`: the service name, as before
        #expect(s.waitingWords(s.current!) == nil)
        send(&s, .expire)  // signs out
        #expect(s.readsPending.isEmpty && s.heldWords == nil)
    }

    @Test func trackReadKeepsTheTrackForTheSession() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) trackReadKeepsTheTrackForTheSession") }

        var s = playing()
        let radio = Track(id: "spotify:track:radio", title: "Radio", artist: "Band", duration: 200, coverID: "ab")
        send(&s, .trackRead(radio.id, radio))  // not asked for: ignored
        #expect(s.extraTracks.isEmpty)
        send(&s, .trackChanged(radio.id, playing: true, generation: 1), .trackRead(radio.id, radio))
        #expect(s.track(s.current!) == radio && s.trackReads.isEmpty)
        #expect(send(&s, .trackChanged("f1", playing: true, generation: 1), .trackChanged(radio.id, playing: true, generation: 1)) == [])  // known now
        for i in 0..<extraTrackLimit {  // the oldest goes first
            let id = "spotify:track:\(i)"
            send(&s, .trackChanged(id, playing: true, generation: 1), .trackRead(id, Track(id: id, title: "", artist: "", duration: 1)))
        }
        #expect(s.extraTracks.count == extraTrackLimit && !s.extraTracks.contains(radio))
        send(&s, .trackChanged("spotify:track:late", playing: true, generation: 1))
        send(&s, .expire)  // signs out
        #expect(!s.signedIn && s.extraTracks.isEmpty && s.trackReads.isEmpty)
        send(&s, .trackRead("spotify:track:late", radio))  // from before the sign-out
        #expect(s.extraTracks.isEmpty)
    }

    /// CLA-223: the merged Songs queue can play a song that the list on screen lacks. Its
    /// details are read, once, as a Spotify track's.
    @Test func trackChangedReadsAnUnknownAppleMusicSongOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) trackChangedReadsAnUnknownAppleMusicSongOnce") }

        var s = playing()
        let song = "applemusic:song:i.ABC"
        #expect(send(&s, .trackChanged(song, playing: true, generation: 1)) == [.readTrack(song)])
        #expect(send(&s, .trackChanged("f1", playing: true, generation: 1), .trackChanged(song, playing: true, generation: 1)) == [])  // asked already
        send(&s, .trackRead(song, Track(id: song, title: "Bad to the Bone", artist: "George Thorogood", duration: 293)))
        #expect(s.track(s.current!)?.title == "Bad to the Bone")
    }

    @Test func adoptedShowsWhatSpotifyPlaysWithoutOpeningNowPlaying() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) adoptedShowsWhatSpotifyPlaysWithoutOpeningNowPlaying") }

        var s = mainMenu()
        send(&s, .wheel(4))  // Liked Songs
        #expect(send(&s, .adopted(track: "f2", playlist: "focus", playing: false, position: 12, generation: 0)) == [])
        #expect(s.current == TrackRef(playlist: "focus", track: "f2") && !s.isPlaying && s.t == 12)
        #expect(s.top.screen == .main && s.rows(for: s.top) == [.nowPlaying, .coverFlow, .playlists, .artists, .albums, .likedSongs, .shuffleSongs, .settings])
        #expect(s.top.sel == 5)  // still Liked Songs
        #expect(send(&s, .play) == [.resume] && s.isPlaying)  // Play works at once
        s = mainMenu()
        send(&s, .adopted(track: "zz", playlist: nil, playing: true, position: 3, generation: 0))  // a station
        #expect(s.current == TrackRef(playlist: "", track: "zz") && s.isPlaying)
        #expect(send(&s, .next) == [.next(generation: 1)])
        s = mainMenu()  // a track from outside the library: its details are read, as after `.trackChanged`
        let radio = "spotify:track:radio"
        #expect(send(&s, .adopted(track: radio, playlist: nil, playing: true, position: 0, generation: 0)) == [.readTrack(radio)])
        s = playing()  // a load is in flight: the load wins
        #expect(send(&s, .adopted(track: "f5", playlist: "focus", playing: true, position: 40, generation: 1)) == [])
        #expect(s.current?.track == "f0" && s.t == 0)
        s = mainMenu()
        s.playGen = 2
        send(&s, .adopted(track: "f1", playlist: "focus", playing: true, position: 0, generation: 1))  // stale
        #expect(s.current == nil)
    }

    @Test func loadFailedShowsWhatPlayedBeforeTheLoad() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) loadFailedShowsWhatPlayedBeforeTheLoad") }

        var s = playing(2)
        send(&s, .position(40, generation: 1))
        send(&s, .menu, .wheel(3), .select)  // Focus track 5
        #expect(s.current?.track == "f5" && s.t == 0 && s.beforeLoad != nil)
        send(&s, .loadFailed("Old", generation: 1))  // from an earlier load
        #expect(s.current?.track == "f5")
        #expect(send(&s, .loadFailed("That didn’t play. Try again", generation: 2)) == [])
        #expect(s.current == TrackRef(playlist: "focus", track: "f2") && s.t == 40 && s.isPlaying)
        #expect(s.toast == "That didn’t play. Try again" && s.beforeLoad == nil)
        send(&s, .play)  // paused before the load: it stays paused after the failure
        send(&s, .menu, .wheel(1), .select, .loadFailed("x", generation: 3))
        #expect(s.current?.track == "f2" && !s.isPlaying)
        s = playing()  // the first load fails: nothing plays, so nothing shows
        #expect(send(&s, .loadFailed("We need the Spotify app to play music", generation: 1)) == [])
        #expect(s.current == nil && !s.isPlaying && s.t == 0 && s.toast == "We need the Spotify app to play music")
        #expect(s.top.screen == .tracks(playlist: "focus"))  // no empty Now Playing: back to the list
        #expect(s.stack[0].sel == 1 && s.rows(for: s.stack[0])[1] == .playlists)  // the main menu keeps its pick
        s = playing(2)
        send(&s, .menu, .wheel(1), .select, .position(1, generation: 2))  // the second load plays
        #expect(s.beforeLoad == nil && !s.loadPending)
        s = playing(2)  // a second pick while the first load is in flight
        send(&s, .position(40, generation: 1), .menu, .wheel(1), .select, .menu, .wheel(1), .select)
        send(&s, .loadFailed("x", generation: 3))
        #expect(s.current?.track == "f2" && s.t == 40)  // what still plays, not the first pick
    }

    @Test func playAfterAFailedAppleMusicPickLoadsThatPickAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playAfterAFailedAppleMusicPickLoadsThatPickAgain") }
  // library sync fix B
        var s = playing(2)
        s.service = .appleMusic
        send(&s, .position(40, generation: 1), .play)  // paused on Focus track 2
        send(&s, .menu, .wheel(3), .select)  // Focus track 5
        let gen = s.playGen
        send(&s, .loadFailed("That song can’t play here", generation: gen))
        #expect(s.current == TrackRef(playlist: "focus", track: "f2") && !s.isPlaying && s.top.screen == .now)
        #expect(s.failedPick == TrackRef(playlist: "focus", track: "f5"))
        let depth = s.stack.count
        #expect(send(&s, .play) == [.load(trackID: "f5", context: "focus", autoplay: true, generation: gen + 1)])
        #expect(s.current?.track == "f5" && s.isPlaying && s.failedPick == nil && s.stack.count == depth)
        send(&s, .loadFailed("That song can’t play here", generation: gen + 1))  // fails again
        #expect(s.current == TrackRef(playlist: "focus", track: "f2") && s.t == 40 && !s.isPlaying)
        #expect(s.failedPick?.track == "f5")  // Play tries once more
        send(&s, .next)
        #expect(s.failedPick == nil)  // the user moves on in the old queue
        send(&s, .menu, .wheel(3), .select)
        send(&s, .loadFailed("x", generation: s.playGen))
        #expect(s.failedPick != nil)
        s.t = 40
        #expect(send(&s, .prev) == [.seek(0, generation: s.playGen)])  // past 3 s: Prev restarts the song on screen
        #expect(s.failedPick == nil)
        // The old song played on: Pause forgets the pick, and the next Play resumes the old song.
        s = playing(2)
        s.service = .appleMusic
        send(&s, .position(1, generation: 1), .menu, .wheel(3), .select)
        send(&s, .loadFailed("x", generation: s.playGen))
        #expect(s.isPlaying && s.failedPick != nil)
        #expect(send(&s, .play) == [.pause] && s.failedPick == nil)
        #expect(send(&s, .play) == [.resume])
        // A song change from the old queue forgets it too.
        send(&s, .play, .menu, .wheel(3), .select)
        send(&s, .loadFailed("x", generation: s.playGen))
        send(&s, .trackChanged("f3", playing: false, generation: s.playGen))
        #expect(s.failedPick == nil)
        // Spotify keeps its old behavior: Play resumes what shows.
        s = playing(2)
        send(&s, .position(1, generation: 1), .play, .menu, .wheel(3), .select)
        send(&s, .loadFailed("x", generation: s.playGen))
        #expect(s.failedPick == nil && send(&s, .play) == [.resume])
    }

    @Test func openingAStaleListReadsItAgainInTheBackground() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) openingAStaleListReadsItAgainInTheBackground") }

        var s = mainMenu()
        send(&s, openFocus(1))  // read at 100
        #expect(send(&s, .menu, .select, now: 219) == [])  // not stale yet: no read
        #expect(send(&s, .menu, .select, now: 220) == [.refreshTracks(playlist: "focus")])
        #expect(!s.top.loading && s.rows(for: s.top).count == 8)  // the old rows show at once
        #expect(send(&s, .menu, .select, now: 300) == [])  // one refresh at a time
        #expect(send(&s, .menu, .menu, .select, now: 300) == [.refreshPlaylists])  // the playlist list too
        s.refreshing = []
        send(&s, .offline(true))
        #expect(send(&s, .select, .menu, now: 400) == [])  // offline: no read
    }

    @Test func activatedReadsTheShownListsAgainAfter30s() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) activatedReadsTheShownListsAgainAfter30s") }

        var s = mainMenu()
        #expect(send(&s, .activated) == [])  // nothing read yet
        send(&s, openFocus(1))  // read at 100
        #expect(send(&s, .activated, now: 129) == [])
        #expect(send(&s, .activated, now: 130) == [.refreshTracks(playlist: "focus"), .refreshPlaylists])
        #expect(send(&s, .activated, now: 200) == [])  // already running
        s.refreshing = []
        send(&s, .menu, .menu)  // the main menu: only the playlist list
        #expect(send(&s, .activated, now: 300) == [.refreshPlaylists])
        s = afterSetup()
        #expect(send(&s, .activated) == [])  // signed out
    }

    @Test func libraryStaleReadsTheShownListsAgainAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) libraryStaleReadsTheShownListsAgainAtOnce") }

        var s = mainMenu()
        send(&s, openFocus(1))
        #expect(send(&s, .libraryStale, now: 101) == [.refreshTracks(playlist: "focus"), .refreshPlaylists])
        #expect(s.readAt.isEmpty)
        s.refreshing = []
        send(&s, .menu, .menu, .wheel(3), .select, now: 102)  // Liked Songs: not read yet, so it loads
        #expect(send(&s, .libraryStale, now: 103) == [.refreshPlaylists])  // the loading list is not read twice
    }

    @Test func afterAWakeAppleMusicListsCountAsOld() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterAWakeAppleMusicListsCountAsOld") }
  // library sync fix E: the app sends .libraryStale
        var s = mainMenu()
        s.service = .appleMusic
        send(&s, openFocus(1))
        s.readAt[AppState.artistsKey] = 100
        #expect(send(&s, .libraryStale, now: 101) == [.refreshTracks(playlist: "focus"), .refreshPlaylists])
        #expect(s.readAt.isEmpty)  // every list, the artists too, reads again when it opens
    }

    @Test func tracksRefreshedKeepsTheSelectedSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tracksRefreshedKeepsTheSelectedSong") }

        var s = mainMenu()
        send(&s, openFocus(1))
        send(&s, .wheel(6))  // f6
        let added = Track(id: "new", title: "New", artist: "x", duration: 30)
        send(&s, .tracksRefreshed(playlist: "focus", tracks: [added]))  // not asked for: ignored
        #expect(s.tracks(in: "focus").count == 8)
        s.refreshing = ["focus"]
        send(&s, .tracksRefreshed(playlist: "focus", tracks: [added] + focus.tracks), now: 500)
        #expect(s.top.sel == 7 && s.rows(for: s.top)[7] == .track("f6") && s.top.off == 7 - s.shownRows + 1)
        #expect(s.readAt["focus"] == 500 && s.refreshing.isEmpty)
        s.refreshing = ["focus"]
        send(&s, .tracksRefreshed(playlist: "focus", tracks: nil))  // failed: the old rows stay
        #expect(s.tracks(in: "focus").count == 9 && s.refreshing.isEmpty)
        s.refreshing = ["focus"]
        send(&s, .tracksRefreshed(playlist: "focus", tracks: Array(focus.tracks.prefix(3))))  // f6 left
        #expect(s.top.sel == 2)
    }

    @Test func tracksRefreshedKeepsThePlayingSongWhenItLeaves() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tracksRefreshedKeepsThePlayingSongWhenItLeaves") }

        var s = playing(3)
        s.refreshing = ["focus"]
        send(&s, .tracksRefreshed(playlist: "focus", tracks: Array(focus.tracks.prefix(2))))
        #expect(s.current?.track == "f3" && s.track(s.current!) == focus.tracks[3])
    }

    @Test func playlistsRefreshedKeepsThePlayingSongWhenItsPlaylistLeaves() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playlistsRefreshedKeepsThePlayingSongWhenItsPlaylistLeaves") }

        var s = playing(3)
        s.refreshing = [""]
        send(&s, .playlistsRefreshed([Playlist(id: "mix", name: "Mix", tracks: [], trackCount: 3)]))
        #expect(s.tracks(in: "focus").isEmpty && s.track(s.current!) == focus.tracks[3])
    }

    @Test func playlistsRefreshedKeepsTheSelectedPlaylist() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playlistsRefreshedKeepsTheSelectedPlaylist") }

        var s = mainMenu()
        send(&s, openFocus(1) + [.menu])  // on Playlists, Focus selected
        let mix = Playlist(id: "mix", name: "Mix", tracks: [], trackCount: 3)
        s.refreshing = [""]
        send(&s, .playlistsRefreshed([mix, focusInfo]), now: 600)
        #expect(s.rows(for: s.top) == [.playlist("mix"), .playlist("focus")] && s.top.sel == 1)
        #expect(s.tracks(in: "focus").count == 8 && s.readAt[""] == 600)  // read tracks stay
        s.refreshing = [""]
        send(&s, .expire)  // signs out
        #expect(s.readAt.isEmpty && s.refreshing.isEmpty)
        send(&s, .playlistsRefreshed([mix]))  // from before the sign-out
        #expect(s.library.isEmpty)
    }

    @Test func playbackFailedPausesAndShowsToast() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playbackFailedPausesAndShowsToast") }

        var s = playing()
        send(&s, .playbackFailed("Old", generation: 0))  // stale load
        #expect(s.isPlaying && s.toast.isEmpty)  // unchanged
        #expect(send(&s, .playbackFailed("Install Spotify to play music", generation: 1)) == [])
        #expect(!s.isPlaying && s.toast == "Install Spotify to play music" && s.current?.track == "f0")
    }

    @Test func playlistsLoadedIgnoresStaleTokens() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playlistsLoadedIgnoresStaleTokens") }

        var s = mainMenu()
        send(&s, .wheel(1), .select, .playlistsLoaded(token: 99, playlists: [focusInfo]))
        #expect(s.top.loading && !s.playlistsLoaded)
        send(&s, .playlistsLoaded(token: 1, playlists: [focusInfo]))
        #expect(!s.top.loading && !s.top.error && s.playlistsLoaded)
        #expect(s.rows(for: s.top) == [.playlist("focus")] && s.library[0].trackCount == 8)
    }

    @Test func tracksLoadedIgnoresStaleTokensAndFillsThePlaylist() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tracksLoadedIgnoresStaleTokensAndFillsThePlaylist") }

        var s = mainMenu()
        send(&s, .wheel(1), .select, .playlistsLoaded(token: 1, playlists: [focusInfo]), .select)
        #expect(s.top.loading && s.rows(for: s.top) == [])
        send(&s, .tracksLoaded(token: 1, playlist: "focus", tracks: focus.tracks))  // stale
        #expect(s.top.loading && !s.loadedTracks.contains("focus"))
        send(&s, .tracksLoaded(token: 2, playlist: "focus", tracks: focus.tracks))
        #expect(!s.top.loading && s.rows(for: s.top).count == 8 && s.loadedTracks == ["focus"])
        send(&s, .menu, .menu, .wheel(3), .select, .tracksLoaded(token: 3, playlist: Playlist.likedSongsID, tracks: liked.tracks))
        #expect(s.library.map(\.id) == [Playlist.likedSongsID, "focus"])  // Liked Songs goes first
    }

    /// CLA-103: the liked list takes its name from the `Library`, such as "Favorite Songs".
    @MainActor @Test func likedListTakesItsNameFromTheLibrary() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) likedListTakesItsNameFromTheLibrary") }

        let library = FakeLibrary()
        library.words = .appleMusic
        var s = Store(player: FakePlayer(), library: library, state: mainMenu()).state
        #expect(s.likedSongsName == "Favorite Songs")
        send(&s, .play, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks))
        #expect(s.library.first?.name == "Favorite Songs")
        #expect(Store(player: FakePlayer(), library: FakeLibrary()).state.likedSongsName == "Liked Songs")
        #expect(Album.isID("applemusic:album:x") && Album.isID("spotify:album:x") && !Album.isID("applemusic:song:x"))
    }

    @Test func listsReadOnceOpenAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) listsReadOnceOpenAtOnce") }

        var s = mainMenu()
        send(&s, openFocus(1))
        #expect(send(&s, .menu, .menu, .select) == [] && !s.top.loading && s.top.screen == .playlists)
        #expect(send(&s, .select) == [] && !s.top.loading && s.rows(for: s.top).count == 8)
    }

    @Test func playlistsReloadKeepsTracksAlreadyRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playlistsReloadKeepsTracksAlreadyRead") }

        var s = mainMenu()
        send(&s, openFocus(1))
        let other = Playlist(id: "other", name: "Other", tracks: [], trackCount: 3)
        s.playlistsLoaded = false  // as if the list must be read again
        send(&s, .menu, .menu, .select, .playlistsLoaded(token: 3, playlists: [other, focusInfo]))
        #expect(s.tracks(in: "focus") == focus.tracks && s.rows(for: s.top) == [.playlist("other"), .playlist("focus")])
        s.playlistsLoaded = false
        send(&s, .menu, .select, .playlistsLoaded(token: 4, playlists: [other]))  // Focus is gone
        #expect(s.loadedTracks.isEmpty && s.library.map(\.id) == ["other"])
    }

    @Test func tracksReloadThatReordersKeepsCurrentTrack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tracksReloadThatReordersKeepsCurrentTrack") }

        var s = playing(2)
        s.loadedTracks = []  // as if Focus must be read again
        send(&s, .menu, .menu, .select, .tracksLoaded(token: 3, playlist: "focus", tracks: focus.tracks.reversed()))
        #expect(s.track(s.current!)?.id == "f2")
    }

    @Test func loginAndRestorePrefetchTheLibrary() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) loginAndRestorePrefetchTheLibrary") }

        var s = afterSetup()
        #expect(send(&s, .select, .authDone(token: 1, ok: true), .select) == [.logIn(token: 1), .prefetch, .readArtTracks(token: 1, playlist: Playlist.likedSongsID)])
        s = afterSetup()
        #expect(send(&s, .launch, .restored(token: 1, ok: true)) == [.restoreSession(token: 1, ask: false), .prefetch, .readArtTracks(token: 1, playlist: Playlist.likedSongsID)])
        s = afterSetup()
        #expect(send(&s, .launch, .restored(token: 1, ok: false)) == [.restoreSession(token: 1, ask: false)])
    }

    @Test func authDoneSignsInOrFailsOffline() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) authDoneSignsInOrFailsOffline") }

        var s = afterSetup()
        #expect(send(&s, .select) == [.logIn(token: 1)])
        send(&s, .offline(true), .authDone(token: 1, ok: false))  // offline, the login fails
        #expect(s.top.screen == .loginFailed && !s.signedIn)
        #expect(send(&s, .offline(false), .select) == [.logIn(token: 2)])  // Try again
        send(&s, .authDone(token: 1, ok: true))  // late, from the first attempt
        #expect(s.top == Frame(screen: .auth, token: 2) && !s.signedIn)
        send(&s, .reset, .select, .authDone(token: 2, ok: true))  // from before the reset
        #expect(s.top.screen == .auth && !s.signedIn)
        send(&s, .offline(true), .authDone(token: 3, ok: true))  // a login that worked counts offline too
        #expect(s.stack == [Frame(screen: .loggedIn)] && s.signedIn && s.beatUntil == 101.5)
        send(&s, .tick, now: 101.4)  // "You’re in" shows for 1.5 s
        #expect(s.top.screen == .loggedIn)
        send(&s, .tick, now: 101.5)
        #expect(s.stack == [Frame(screen: .main)] && s.beatUntil == 0 && s.toast.isEmpty)
    }

    /// Card AX, change 171: a failed login says so, with Try again and Cancel. No toast.
    @Test func aFailedLoginOffersTryAgainAndCancel() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedLoginOffersTryAgainAndCancel") }

        var s = afterSetup()
        send(&s, .select, .authDone(token: 1, ok: false))
        #expect(s.stack == [Frame(screen: .login), Frame(screen: .loginFailed)] && !s.signedIn && s.toast.isEmpty)
        #expect(s.rows(for: s.top) == [.tryAgain, .cancel] && s.top.sel == 0)
        #expect(send(&s, .wheel(1), .select).isEmpty)  // Cancel: back to the login
        #expect(s.stack == [Frame(screen: .login)] && !s.navForward)
        send(&s, .select, .authDone(token: 2, ok: false), .menu)  // MENU goes back to the login too
        #expect(s.stack == [Frame(screen: .login)])
    }

    /// Card AX, change 170: while the browser is open, the login can open it again or stop.
    @Test func theLoginWaitOpensTheBrowserAgainOrCancels() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLoginWaitOpensTheBrowserAgainOrCancels") }

        var s = afterSetup()
        send(&s, .select)
        #expect(s.rows(for: s.top) == [.openBrowser, .cancel] && s.top.sel == 0)
        let seq = s.navSeq
        #expect(send(&s, .select) == [.logIn(token: 2)])  // the bridge stops the first login
        #expect(s.stack == [Frame(screen: .login), Frame(screen: .auth, token: 2)] && s.navSeq == seq)  // no slide
        send(&s, .authDone(token: 1, ok: false))  // the first login reports that it stopped
        #expect(s.top == Frame(screen: .auth, token: 2))
        #expect(send(&s, .wheel(1), .select) == [.cancelLogIn])  // Cancel
        #expect(s.stack == [Frame(screen: .login)])
    }

    /// Card AX, change 175: "You’re in" goes on after 1.5 s, or at once with a press. MENU does nothing.
    @Test func youreInGoesOnAfterABeatOrAPress() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) youreInGoesOnAfterABeatOrAPress") }

        var s = afterSetup()
        send(&s, .select, .authDone(token: 1, ok: true), now: 10)
        #expect(s.stack == [Frame(screen: .loggedIn)] && s.rows(for: s.top).isEmpty && s.beatUntil == 11.5)
        send(&s, .menu, .wheel(1), now: 10.5)
        #expect(s.stack == [Frame(screen: .loggedIn)])
        send(&s, .select, now: 10.6)
        #expect(s.stack == [Frame(screen: .main)] && s.beatUntil == 0)
        send(&s, .tick, now: 12)  // the beat ended already: nothing more
        #expect(s.stack == [Frame(screen: .main)])
    }

    @Test func menuCancelsLogin() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) menuCancelsLogin") }

        var s = afterSetup()
        send(&s, .select)
        #expect(send(&s, .menu) == [.cancelLogIn])
        #expect(s.stack == [Frame(screen: .login)])
        send(&s, .authDone(token: 1, ok: false))  // the cancelled login reports late
        #expect(s.stack == [Frame(screen: .login)] && s.toast == "")
    }

    @Test func launchRestoresTheStoredLogin() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) launchRestoresTheStoredLogin") }

        var s = afterSetup()
        #expect(send(&s, .launch) == [.restoreSession(token: 1, ask: false)])
        #expect(s.restoring && s.stack == [Frame(screen: .main)] && !s.signedIn)  // CLA-120: the main menu at once
        send(&s, .restored(token: 1, ok: true))
        #expect(s.stack == [Frame(screen: .main)] && s.signedIn && !s.restoring && s.toast == "")
        #expect(send(&s, .launch) == [])  // already signed in
    }

    @Test func failedRestoreOffersLogIn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) failedRestoreOffersLogIn") }

        var s = afterSetup()
        send(&s, .launch, .restored(token: 1, ok: false))
        #expect(s.stack == [Frame(screen: .login)] && !s.signedIn && !s.restoring)
        #expect(s.rows(for: s.top) == [.logIn])
    }

    @Test func noReadWhileRestoring() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noReadWhileRestoring") }

        var s = afterSetup()
        // CLA-120: the main menu shows, and a list opens in its loading state with no read yet.
        #expect(send(&s, .launch, .wheel(1), .select, .menu) == [.restoreSession(token: 1, ask: false)])
        #expect(s.stack.map(\.screen) == [.main] && s.restoring)  // back on the main menu, Playlists still selected
        send(&s, .reset, .restored(token: 1, ok: true))  // from before the reset
        #expect(s.stack == [Frame(screen: .login)] && !s.signedIn)
    }

    @Test func offlinePausesPlayback() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offlinePausesPlayback") }

        var s = playing()
        #expect(send(&s, .offline(true)) == [.pause])
        #expect(s.offline && !s.isPlaying && s.toast == "Paused while you’re offline")
        send(&s, .menu, .select)  // Focus track 0
        #expect(s.top.screen == .tracks(playlist: "focus") && s.toast == "You’re offline right now")
    }

    @Test func expireSignsOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) expireSignsOut") }

        var s = afterSetup()
        #expect(send(&s, .expire) == [] && s.toast == "")
        s = playing()
        send(&s, .offline(true), .offline(false))  // a toast that still shows
        #expect(s.toast == "Paused while you’re offline")
        #expect(send(&s, .expire) == [.stop, .logOut])
        #expect(s.stack == [Frame(screen: .login)] && !s.signedIn && s.current == nil && s.library.isEmpty)
        #expect(!s.playlistsLoaded && s.loadedTracks.isEmpty)
        // Card AX, change 181: no toast. The login screen says "Log in again".
        #expect(s.toast == "" && s.sessionEnded)
        // The same login screens; after the login, the main menu with no library read (AY).
        send(&s, .select)
        #expect(s.top.screen == .auth && s.sessionEnded)
        send(&s, .authDone(token: s.authAttempt, ok: true))
        #expect(s.stack == [Frame(screen: .loggedIn)] && !s.sessionEnded)
        send(&s, .select)
        #expect(s.stack == [Frame(screen: .main)])
    }

    @Test func resetRestoresInitialState() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) resetRestoresInitialState") }

        var s = playing()
        #expect(send(&s, .reset) == [.stop])
        var fresh = afterSetup()
        fresh.tok = s.tok; fresh.playGen = s.playGen; fresh.authAttempt = s.authAttempt; fresh.artTok = s.artTok
        (fresh.navSeq, fresh.wholeSeq, fresh.wholeCame) = (s.navSeq, s.wholeSeq, s.wholeCame)  // CLA-375 part 2: kept too
        fresh.launchUse = s.launchUse  // CLA-203: this launch's counts go on over a reset
        #expect(s == fresh && s.tok == 2 && s.navSeq > 0)  // the reset keeps the screen identity: no slide
        send(&s, .select, .authDone(token: 2, ok: true), .select, .wheel(1), .select, .playlistsLoaded(token: 1, playlists: [focusInfo]))  // late load from before reset
        #expect(s.top.loading && s.top.token == 3)
    }

    @Test func logOutGoesThroughConfirm() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) logOutGoesThroughConfirm") }

        var s = playing()
        send(&s, .menu, .menu, .menu, .wheel(6), .select, .wheel(9), .select)
        #expect(s.top.screen == .confirm)
        send(&s, .select)  // Cancel
        #expect(s.top.screen == .settings)
        #expect(send(&s, .select, .wheel(1), .select) == [.stop, .logOut])
        #expect(s.top.screen == .login && s.toast == "" && s.current == nil)  // change 181: no toast
        #expect(!s.sessionEnded)  // the normal login words
    }
}

@MainActor final class FakePlayer: Player {
    var calls: [String] = []
    func load(trackID: String, context: String?, autoplay: Bool, generation: Int) {
        calls.append("load \(trackID) \(context ?? "-") \(autoplay)")
    }
    func pause() { calls.append("pause") }
    func resume() { calls.append("resume") }
    func stop() { calls.append("stop") }
    func next(generation: Int) { calls.append("next") }
    func prev(generation: Int) { calls.append("prev") }
    func setShuffle(_ on: Bool) { calls.append("shuffle \(on)") }
    func setRepeat(_ mode: RepeatMode) { calls.append("repeat \(mode.rawValue)") }
    func seek(to seconds: Double, generation: Int) { calls.append("seek \(seconds)") }
    func setVolume(_ percent: Int) { calls.append("volume \(percent)") }
    func quit() { calls.append("quit") }
    /// CLA-168: kept apart from `calls`, so the other tests do not see it.
    var active: Bool?
    func setActive(_ on: Bool) { active = on }
}

@MainActor @Test func storeRunsEffectsAgainstPlayer() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) storeRunsEffectsAgainstPlayer") }

    let player = FakePlayer()
    var s = playing()
    s.isPlaying = true
    let store = Store(player: player, library: FakeLibrary(), state: s, env: Dependencies(now: { 0 }, random: { _ in 0 }))
    store.send(.play)
    store.send(.wheel(1))
    store.send(.next)
    store.send(.prev)
    #expect(player.calls == ["pause", "volume 65", "next", "prev"])
}

/// The wheel clicks only when a step moves something. Past an end it is silent.
@MainActor @Test func wheelClicksOnlyWhenSomethingMoves() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) wheelClicksOnlyWhenSomethingMoves") }

    var s = mainMenu()  // seven rows
    let store = Store(player: FakePlayer(), library: FakeLibrary(), state: s, env: Dependencies(now: { 0 }, random: { _ in 0 }))
    var clicks = 0
    store.onWheelStep = { clicks += 1 }
    store.send(.wheel(-1))  // already at the top
    #expect(clicks == 0)
    for _ in 0..<5 { store.send(.wheel(1)) }
    #expect(clicks == 5 && store.state.top.sel == 6)  // the fifth quick step moves 2 rows (`WheelSpeed`)
    store.send(.wheel(1))  // already at the bottom
    #expect(clicks == 5)
    store.send(.select)  // a button press is not a wheel step
    #expect(clicks == 5)

    s = playing()
    s.volume = 100
    #expect(!wheelMoved(from: s, to: { var n = s; send(&n, .wheel(1)); return n }()))  // the volume bar is full
    #expect(wheelMoved(from: s, to: { var n = s; send(&n, .wheel(-1)); return n }()))
    send(&s, .select)  // the scrub bar, at 0 s
    #expect(!wheelMoved(from: s, to: { var n = s; send(&n, .wheel(-1)); return n }()))
    #expect(wheelMoved(from: s, to: { var n = s; send(&n, .wheel(1)); return n }()))
}

/// The shuffle slider has two stops and the repeat slider three. Past the end stops, no click.
@Test func sliderEndsAreSilent() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) sliderEndsAreSilent") }

    var s = playing()
    send(&s, .select, .select)  // the shuffle slider, at Off
    func moves(_ d: Int) -> Bool {
        var n = s; send(&n, .wheel(d))
        defer { s = n }
        return wheelMoved(from: s, to: n)
    }
    #expect(!moves(-1))  // Off is the left end
    #expect(moves(1))  // Songs
    #expect(!moves(1))  // Songs is the right end
    send(&s, .select)  // the repeat slider: Off, One, All
    #expect(!moves(-1))
    #expect(moves(1) && moves(1))  // One, then All
    #expect(!moves(1))
    #expect(moves(-1))
}

@MainActor final class FakeLibrary: Library {
    var fetches: [String] = []
    var loginResult: LoginResult = .ok
    var words = LibraryWords.spotify
    var calls: [String] = []
    /// CLA-190: set, the playlist list read fails with this engine error number.
    var failing: Int?
    func playlists() async -> [Playlist]? { fetches.append("playlists"); return failing == nil ? [focusInfo] : nil }
    func failureStatus(of key: String) -> Int? { key.isEmpty ? failing : nil }
    func tracks(of playlist: String) async -> [Track]? {
        fetches.append(playlist)
        onProgress?(playlist, 1, 2, 1)  // how far, before the result, as the bridge reports it
        return library.first { $0.id == playlist }?.tracks
    }
    var extra: [String: Track] = [:]
    func rereadPlaylists() async -> [Playlist]? { fetches.append("reread playlists"); return [focusInfo] }
    func reread(_ playlist: String) async -> [Track]? {
        fetches.append("reread \(playlist)"); return library.first { $0.id == playlist }?.tracks
    }
    func track(_ id: String) async -> Track? { fetches.append(id); return extra[id] }
    /// CLA-338: the one song, from its list's songs: [] when it is not there, nil for an unknown list.
    /// CLA-338: set, the restore read answers this (e.g. the song under another ID).
    var resumeAnswer: [Track]??
    func resumeSong(_ id: String, in list: String) async -> [Track]? {
        fetches.append("resume \(id)")
        if let resumeAnswer { return resumeAnswer }
        return library.first { $0.id == list }?.tracks.filter { $0.id == id }
    }
    func artists() async -> [Playlist]? { fetches.append("artists"); return [] }
    /// What each prefetch answers, in turn (the last one repeats). `holdFirst` keeps the first
    /// one running until it turns off.
    var counts = [LibraryCount(playlists: nil, songs: nil)], holdFirst = false, prefetches = 0
    func prefetch() async -> LibraryCount {
        calls.append("prefetch")
        let n = prefetches; prefetches += 1
        while n == 0 && holdFirst { await Task.yield() }
        return counts[min(n, counts.count - 1)]
    }
    func logIn(page: String?) async -> LoginResult { calls.append(page.map { "logIn \($0)" } ?? "logIn"); return loginResult }
    func cancelLogIn() async { calls.append("cancelLogIn") }
    func restoreSession() async -> LoginResult { calls.append("restoreSession"); return loginResult }
    /// CLA-202: each restore's `asking`, in order (false: the launch, which must not prompt).
    var restoreAsks: [Bool] = []
    func restoreSession(asking: Bool) async -> LoginResult { restoreAsks.append(asking); return await restoreSession() }
    func logOut() { calls.append("logOut") }
    var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)?
}

@MainActor @Test func storeReadsAnUnknownTrack() async {
    let lib = FakeLibrary()
    let radio = Track(id: "spotify:track:radio", title: "Radio", artist: "Band", duration: 200)
    lib.extra[radio.id] = radio
    let store = Store(player: FakePlayer(), library: lib, state: playing(), env: Dependencies(now: { 0 }, random: { _ in 0 }))
    store.send(.trackChanged(radio.id, playing: true, generation: 1))
    while store.state.extraTracks.isEmpty { await Task.yield() }
    #expect(store.state.track(store.state.current!) == radio && lib.fetches.last == radio.id)
}

@MainActor @Test func storeRereadsAStaleList() async {
    let lib = FakeLibrary()
    var s = mainMenu()
    send(&s, openFocus(1))
    let store = Store(player: FakePlayer(), library: lib, state: s, env: Dependencies(now: { 1000 }, random: { _ in 0 }))
    store.send(.menu)
    store.send(.select)
    while !store.state.refreshing.isEmpty { await Task.yield() }
    #expect(lib.fetches == ["reread focus"] && store.state.readAt["focus"] == 1000)
}

@MainActor @Test func storeRunsLoginEffects() async {
    let lib = FakeLibrary()
    let store = Store(player: FakePlayer(), library: lib, state: afterSetup(), env: Dependencies(now: { 0 }, random: { _ in 0 }))
    lib.loginResult = .failed
    store.send(.launch)
    while store.state.restoring { await Task.yield() }
    store.send(.select)  // Log in
    while lib.calls.count < 2 { await Task.yield() }
    #expect(lib.calls == ["restoreSession", "logIn"])
    while store.state.top.screen == .auth { await Task.yield() }
    #expect(store.state.top.screen == .loginFailed)
    store.send(.select)  // Try again
    store.send(.menu)
    while lib.calls.count < 4 { await Task.yield() }
    #expect(lib.calls.suffix(2).sorted() == ["cancelLogIn", "logIn"])
}

@MainActor @Test func storeFetchesLibraryAndDeliversLoaded() async {
    let lib = FakeLibrary()
    var s = afterSetup()
    send(&s, .select, .authDone(token: 1, ok: true), .select)
    let store = Store(player: FakePlayer(), library: lib, state: s, env: Dependencies(now: { 0 }, random: { _ in 0 }))
    store.send(.wheel(1)); store.send(.select)  // Playlists
    #expect(store.state.top.loading)
    await store.settle()
    #expect(lib.fetches == ["playlists"] && !store.state.top.loading && store.state.library == [focusInfo])
    #expect(store.state.rows(for: store.state.top) == [.playlist("focus")])
    store.send(.select)  // Focus
    await store.settle()
    #expect(lib.fetches == ["playlists", "focus"] && store.state.tracks(in: "focus") == focus.tracks)
}

@MainActor @Test func storeRunsPrefetchAfterLogin() async {
    let lib = FakeLibrary()
    let store = Store(player: FakePlayer(), library: lib, state: afterSetup(), env: Dependencies(now: { 0 }, random: { _ in 0 }))
    store.send(.launch)
    while !lib.calls.contains("prefetch") { await Task.yield() }
    #expect(lib.calls == ["restoreSession", "prefetch"])
    // The main menu reads Liked Songs for its covers, once.
    while !store.state.loadedTracks.contains(Playlist.likedSongsID) { await Task.yield() }
    #expect(lib.fetches == [Playlist.likedSongsID] && store.state.tracks(in: Playlist.likedSongsID) == liked.tracks)
}

/// CLA-194: the prefetch's count comes back as `.libraryCounted`, for `app_speed`. The count of a
/// service that is no longer active is dropped.
@MainActor @Test func storeSendsThePrefetchCountOfTheActiveServiceOnly() async {
    let lib = FakeLibrary()
    let spotify = LibraryCount(playlists: [focusInfo], songs: liked.tracks), apple = LibraryCount(playlists: [], songs: [])
    lib.counts = [spotify, apple]
    let store = Store(player: FakePlayer(), library: lib, state: afterSetup(), env: Dependencies(now: { 0 }, random: { _ in 0 }))
    store.send(.launch)
    while store.state.libraryCount == nil { await Task.yield() }
    #expect(store.state.libraryCount == spotify && spotify.playlists == 1 && spotify.songs == 2)

    let held = FakeLibrary()
    held.counts = [spotify, apple]; held.holdFirst = true
    let other = Store(player: FakePlayer(), library: held, state: afterSetup(), env: Dependencies(now: { 0 }, random: { _ in 0 }))
    other.send(.launch)
    while held.prefetches == 0 { await Task.yield() }
    other.send(.wheel((other.state.rows(for: other.state.top).firstIndex(of: .settings) ?? 0) - other.state.top.sel))
    other.send(.select); other.send(.select); other.send(.menu)  // the Service row flips to Apple Music
    #expect(other.state.service == .appleMusic)
    while other.state.libraryCount == nil { await Task.yield() }
    held.holdFirst = false  // the old service's count ends now
    for _ in 0..<50 { await Task.yield() }
    #expect(other.state.libraryCount == apple && held.prefetches == 2)
}

@Test func trackKeepsACoverIDAndDropsAnEmptyOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) trackKeepsACoverIDAndDropsAnEmptyOne") }

    #expect(Track(id: "t", title: "T", artist: "A", duration: 1, coverID: "ab67").coverID == "ab67")
    #expect(Track(id: "t", title: "T", artist: "A", duration: 1, coverID: "").coverID == nil)
    #expect(Track(id: "t", title: "T", artist: "A", duration: 1).coverID == nil)
}

@Suite struct SpotifyAppDeviceTests {
    typealias D = SpotifyAppDevice.Candidate

    // From the spike build 9 log: the Spotify app's software string has no "osx".
    let mac = D(id: "a1", name: "Jason’s Macbook Air 15", type: "COMPUTER")
    let phone = D(id: "p1", name: "iPhone", type: "SMARTPHONE")

    @Test func picksThisMacByNameOrTheOnlyComputer() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) picksThisMacByNameOrTheOnlyComputer") }

        func pick(_ devices: [D], _ name: String?) -> SpotifyAppDevice.Pick {
            SpotifyAppDevice.pick(devices, computerName: name)
        }
        #expect(pick([phone, mac], "jason's macbook air 15") == .found(id: "a1"))
        #expect(pick([phone, mac], "Other Mac") == .found(id: "a1"))
        #expect(pick([phone, mac], nil) == .found(id: "a1"))
        #expect(pick([phone], "Jason’s Macbook Air 15") == .none)
        let second = D(id: "a2", name: "Studio", type: "COMPUTER")
        #expect(pick([mac, second], "Studio") == .found(id: "a2"))
        #expect(pick([mac, second], "Laptop") == .ambiguous)
    }

    @Test func coldStartWaitsForThisMacInsteadOfAnotherComputer() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coldStartWaitsForThisMacInsteadOfAnotherComputer") }

        // Clasify just launched Spotify here. The work PC was in the list before the launch.
        let pc = D(id: "w1", name: "WORK-PC", type: "COMPUTER")
        let before: Set = ["w1", "p1"]
        func pick(_ devices: [D], _ name: String?) -> SpotifyAppDevice.Pick {
            SpotifyAppDevice.pick(devices, computerName: name, excluding: before)
        }
        #expect(pick([phone, pc], "Jason’s Macbook Air 15") == .none)  // keeps waiting
        #expect(pick([phone, pc], nil) == .none)
        #expect(pick([pc, mac], "Jason’s Macbook Air 15") == .found(id: "a1"))
        #expect(pick([pc, mac], "Renamed Mac") == .found(id: "a1"))  // the only new computer
        #expect(pick([pc], "WORK-PC") == .none)  // an excluded name match waits for a new computer
    }

    @Test func sameNameMacFromBeforeTheLaunchIsTakenOnlyAfterTheWait() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) sameNameMacFromBeforeTheLaunchIsTakenOnlyAfterTheWait") }

        // A remote Mac with this Mac's name, or this Mac's own entry from before Spotify quit.
        let twin = D(id: "t1", name: "Jason’s Macbook Air 15", type: "COMPUTER")
        let before: Set = ["t1"]
        func pick(_ devices: [D], afterWait: Bool) -> SpotifyAppDevice.Pick {
            SpotifyAppDevice.pick(devices, computerName: mac.name, excluding: before, allowExcluded: afterWait)
        }
        #expect(pick([twin, mac], afterWait: false) == .found(id: "a1"))  // the new device wins
        #expect(pick([twin, mac], afterWait: true) == .found(id: "a1"))
        #expect(pick([twin], afterWait: false) == .none)  // keep waiting for a new device
        #expect(pick([twin], afterWait: true) == .found(id: "t1"))  // this Mac back with its old ID
    }
}

@Test func backoffDoublesUpToTheLimitAndResets() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) backoffDoublesUpToTheLimitAndResets") }

    var backoff = Backoff()
    #expect((0..<7).map { _ in backoff.failed() } == [2, 4, 8, 16, 32, 60, 60])
    backoff.reset()
    #expect(backoff.failed() == 2)
}

private struct Dropped: Error {}
private struct Other: Error {}

@MainActor @Test func aCommandRetriesOnceAfterTheSessionComesBack() async {
    var tries = 0, reconnects = 0
    let dropped: (any Error) -> Bool = { $0 is Dropped }
    /// Runs one retryOnce, and returns its value or the type of its error.
    func run(reconnectWorks: Bool, failures: Int, error: any Error = Dropped()) async -> String {
        tries = 0
        do {
            return try await retryOnce(after: { reconnects += 1; return reconnectWorks }, when: dropped) {
                tries += 1
                if tries <= failures { throw error }
                return "sent"
            }
        } catch {
            return "\(type(of: error))"
        }
    }
    // Fails with a dropped session, the reconnect works, and the retry goes out.
    #expect(await run(reconnectWorks: true, failures: 1) == "sent")
    #expect(tries == 2 && reconnects == 1)
    // A failed reconnect sends nothing more.
    #expect(await run(reconnectWorks: false, failures: 1) == "Dropped")
    #expect(tries == 1 && reconnects == 2)
    // The retry runs only once.
    #expect(await run(reconnectWorks: true, failures: 2) == "Dropped")
    #expect(tries == 2 && reconnects == 3)
    // Another failure does not log in again.
    #expect(await run(reconnectWorks: true, failures: 1, error: Other()) == "Other")
    #expect(tries == 1 && reconnects == 3)
}

@Test func aNetworkChangeLogsInAgainOnceAfterItSettles() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNetworkChangeLogsInAgainOnceAfterItSettles") }

    var watch = PathWatch()
    // The first path at launch needs no login.
    watch.update("en0 192.168.1.1", at: 0)
    #expect(watch.due == nil)
    let t0 = watch.take(at: 10)
    #expect(!t0)
    // The same path again: nothing changed.
    watch.update("en0 192.168.1.1", at: 1)
    #expect(watch.due == nil)
    // A Wi-Fi switch: no path for a moment, then a new one. The login waits for it to settle.
    watch.update(nil, at: 20)
    #expect(watch.due == nil)
    watch.update("en0 10.0.0.1", at: 21)
    let t1 = watch.take(at: 22)
    #expect(!t1)
    // Another update during the wait moves the login later, so one switch makes one login.
    watch.update("en0 10.0.0.1", at: 22.5)
    let t2 = watch.take(at: 23.5)
    #expect(!t2)
    let t3 = watch.take(at: 24.5)
    #expect(t3)
    let t4 = watch.take(at: 30)
    #expect(!t4)  // once only
    // A path that comes back unchanged after a loss also logs in again.
    watch.update(nil, at: 40)
    watch.update("en0 10.0.0.1", at: 41)
    let t5 = watch.take(at: 43)
    #expect(t5)
    // A new interface with no loss, for example Ethernet plugged in.
    watch.update("en1 10.0.0.1", at: 50)
    let t6 = watch.take(at: 52)
    #expect(t6)
    // No usable path: no login while it is lost.
    watch.update("en0 10.0.0.1", at: 60)
    watch.update(nil, at: 61)
    let t7 = watch.take(at: 70)
    #expect(!t7)
}

@Test func noPathAtLaunchThenAPathNeedsNoLogin() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noPathAtLaunchThenAPathNeedsNoLogin") }

    // The keeper's poll logs in when the session is not alive. This is only for a session that looks alive.
    var watch = PathWatch()
    watch.update(nil, at: 0)
    watch.update("en0 192.168.1.1", at: 1)
    let t8 = watch.take(at: 10)
    #expect(!t8)
}
