import Testing
@testable import ClasifyCore

/// CLA-224: the lock card's keys act on the song that plays, whatever screen is open.
@Suite struct TransportTests {
    /// Cover Flow open, its middle album selected, while "t3" plays from Liked Songs.
    func onCoverFlowWhileASongPlays() -> AppState {
        var s = withCoverFlow(tenAlbums)
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t3")
        s.isPlaying = true
        send(&s, .wheel(1), .select, now: 150)
        return s
    }

    @Test func onCoverFlowTheButtonsMoveTheAlbumsButTheLockKeysSkipTheSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onCoverFlowTheButtonsMoveTheAlbumsButTheLockKeysSkipTheSong") }

        var s = onCoverFlowWhileASongPlays()
        #expect(s.top.screen == .coverFlow)
        let sel = s.top.sel
        // The device's ⏮ moves the albums (card AE)...
        #expect(send(&s, .prev, now: 151) == [] && s.top.sel != sel)
        // ...the lock card's skips the song and leaves the albums where they are.
        let shown = s.top.sel
        var gen = s.playGen
        #expect(send(&s, .transport(.next), now: 152) == [.next(generation: gen + 1)])
        gen = s.playGen
        s.t = 1
        #expect(send(&s, .transport(.prev), now: 153) == [.prev(generation: gen + 1)])
        #expect(s.top.screen == .coverFlow && s.top.sel == shown)
    }

    @Test func theLockPlayPausePausesTheSongAndStartsNoSelectedList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLockPlayPausePausesTheSongAndStartsNoSelectedList") }

        var s = onCoverFlowWhileASongPlays()
        // The device's Play here would start the middle album; the lock card's pauses.
        #expect(send(&s, .transport(.playPause), now: 151) == [.pause])
        #expect(!s.isPlaying && s.current?.track == "t3" && s.top.screen == .coverFlow)
        #expect(send(&s, .transport(.playPause), now: 152) == [.resume])
        #expect(s.isPlaying)
    }

    @Test func aLockPauseDropsAnAlbumStartThatWaitsForItsRead() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLockPauseDropsAnAlbumStartThatWaitsForItsRead") }

        var s = onCoverFlowWhileASongPlays()
        // Play on an album not read yet: it reads behind the covers, then would start.
        send(&s, .play, now: 151)
        let token = try #require(s.startToken)
        #expect(s.startOnCovers)
        #expect(send(&s, .transport(.playPause), now: 152) == [.pause])
        #expect(!s.startOnCovers && s.startToken == nil)
        // The late read starts nothing: the pause stays.
        let album = s.coverFlowAlbums[s.top.sel]
        let tracks = [Track(id: "x1", title: "x1", artist: "a", duration: 100, album: album)]
        let fx = send(&s, .tracksLoaded(token: token, playlist: album.id, tracks: tracks), now: 153)
        #expect(!fx.contains { if case .load = $0 { true } else { false } })
        #expect(!s.isPlaying && s.current?.track == "t3")
    }

    @Test func theLockPrevRestartsASongPast3Seconds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLockPrevRestartsASongPast3Seconds") }

        var s = onCoverFlowWhileASongPlays()
        s.t = 40
        let gen = s.playGen
        #expect(send(&s, .transport(.prev), now: 151) == [.seek(0, generation: gen + 1)])
        #expect(s.t == 0)
    }

    @Test func withNoSongTheLockKeysDoNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withNoSongTheLockKeysDoNothing") }

        var s = withCoverFlow(tenAlbums)
        #expect(send(&s, .transport(.playPause), .transport(.next), .transport(.prev), now: 150) == [])
        #expect(s.current == nil && !s.isPlaying)
    }
}
