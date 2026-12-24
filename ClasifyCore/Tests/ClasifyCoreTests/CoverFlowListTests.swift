import Testing
@testable import ClasifyCore

/// CLA-335 (Jason 15:23 JST 12-15, build 96: "I still see these cover jumps occasionally"): Cover
/// Flow showed "Let Go" with two side albums; about 2 s later, with no touch, two other albums
/// stood at the sides. The All list (CLA-250) came in while Cover Flow showed.
extension AlbumsFromAllTests {
    /// Cover Flow opened on the main menu with the playlist list read and the All list not yet in.
    /// The phone (CLA-335 A is phone only); the Mac test below shows the Mac unchanged.
    func coverFlowBeforeTheAllList(_ platform: Platform = .phone) -> (state: AppState, fx: [Effect]) {
        var s = state(allRead: false, platform: platform)
        s.playlistsLoaded = true
        s.readAt[AppState.readKey(.playlists)] = 100
        s.top.sel = s.rows(for: s.top).firstIndex(of: .coverFlow) ?? -1
        let fx = send(&s, .select, now: 150)
        return (s, fx)
    }

    /// The covers next to the middle, as Cover Flow draws them.
    func sides(_ s: AppState) -> [String] {
        let list = s.coverFlowAlbums
        return [s.top.sel - 1, s.top.sel + 1].map { list.indices.contains($0) ? list[$0].id : "-" }
    }

    @Test func theCoversNextToTheMiddleDoNotChangeByThemselves() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCoversNextToTheMiddleDoNotChangeByThemselves") }

        let start = coverFlowBeforeTheAllList()
        var s = start.state
        #expect(s.top.screen == .coverFlow)
        #expect(start.fx.contains(.readArtTracks(token: s.artTok, playlist: Playlist.allSongsID)))
        // What the open showed, if it showed its covers before the All list came in.
        let shown = s.top.loading ? nil : sides(s)
        send(&s, .artTracksRead(token: s.artTok, playlist: Playlist.allSongsID, tracks: Self.all), now: 151)
        #expect(s.top.screen == .coverFlow && !s.top.loading)
        #expect(shown == nil || shown == sides(s),
                "the covers next to the middle changed with no touch: \(shown ?? []) -> \(sides(s))")
    }

    /// The Mac is not changed (A is phone only; the Mac needs Jason's word): its open shows the
    /// library's albums at once, with no wait, and the All list joins when it comes.
    @Test func theMacOpenDoesNotWaitForTheAllList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacOpenDoesNotWaitForTheAllList") }

        let start = coverFlowBeforeTheAllList(.mac)
        let s = start.state
        #expect(s.top.screen == .coverFlow && !s.top.loading && s.coverFlowHoldAt == nil && !s.coverFlowHoldForAll)
        #expect(start.fx.contains(.readArtTracks(token: s.artTok, playlist: Playlist.allSongsID)))
    }

    /// The play log says when a read changed the list under the open Cover Flow (counts only).
    @MainActor @Test func thePlayLogSaysWhenTheListChangesWhileCoverFlowShows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlayLogSaysWhenTheListChangesWhileCoverFlowShows") }

        // CLA-335: the open waits for the All list at most 3 s; here it comes after that.
        var s = coverFlowBeforeTheAllList().state
        send(&s, .tick, now: 150 + AppState.coverFlowAllHoldLimit)
        #expect(s.top.screen == .coverFlow && !s.top.loading)
        let library = FakeLibrary()
        library.words = .appleMusic  // the Store takes the library's words
        let store = Store(player: FakePlayer(), library: library, state: s,
                          env: Dependencies(now: { 154 }, random: { _ in 0 }), platform: .phone)
        let log = PlayLog()
        log.start()
        store.playLog = log
        store.send(.artTracksRead(token: s.artTok, playlist: Playlist.allSongsID, tracks: Self.all))
        #expect(log.text.contains("cover flow list: 3 -> 5 covers while open, middle kept, from all"))
    }
}
