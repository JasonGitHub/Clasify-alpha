import Testing
@testable import ClasifyCore

/// #1170 (Codex on set #1182): an entry of the inner strip whose songs were never read (a
/// playlist with Cover Flow's All setting, or an album) reads them when it opens or when the
/// bar's Play starts it, as the front's song panel and Cover Flow start do.
@Suite struct InnerSongReadTests {
    static let mix = "p.mix"
    static let songs = [Track(id: "m0", title: "m0", artist: "a", duration: 100, missing: true),
                        Track(id: "m1", title: "m1", artist: "a", duration: 100)]

    /// Wide, with an unread playlist on the strip, in the middle (at rest at 103).
    func mixInTheMiddle() -> AppState {
        var s = InnerAlbumsTests.apple()
        s.library.append(Playlist(id: Self.mix, name: "Road Mix", tracks: []))
        s.coverFlowShows = .all  // after the library change: it renews the albums list
        send(&s, .screenShape(.wide), now: 100)
        let i = s.coverFlowAlbums.firstIndex { $0.id == Self.mix } ?? -1
        #expect(i >= 0)
        send(&s, .flowTap(index: i), now: 100)
        #expect(s.innerAlbum?.id == Self.mix && s.inner.songs == nil)
        return s
    }
    func tap(_ s: AppState) -> Action { .flowTap(index: s.coverFlowAlbums.firstIndex { $0.id == Self.mix } ?? -1) }

    @Test func openingAnUnreadPlaylistReadsItsSongsOnceAndThePageWaitsForThem() {
        var s = mixInTheMiddle()
        let fx = send(&s, tap(s), now: 103)
        let token = s.inner.songs?.token ?? -1
        #expect(s.inner.open && s.innerPage == .loading)
        #expect(fx.contains(.fetchTracks(token: token, playlist: Self.mix)))
        send(&s, .albumClose, now: 104)
        #expect(!send(&s, tap(s), now: 105).contains { if case .fetchTracks = $0 { true } else { false } })
        send(&s, .tracksLoaded(token: token, playlist: Self.mix, tracks: Self.songs), now: 106)
        #expect(s.innerPage == .songs && s.tracks(in: Self.mix).count == 2 && s.inner.songs == nil)
        #expect(s.current == nil && s.stack == [Frame(screen: .main)])  // opening plays nothing
    }

    @Test func aFailedReadShowsCantReachAndOpeningAgainReadsAgain() {
        var s = mixInTheMiddle()
        send(&s, tap(s), now: 103)
        let first = s.inner.songs?.token ?? -1
        send(&s, .tracksLoaded(token: first, playlist: Self.mix, tracks: nil), now: 104)
        #expect(s.innerPage == .cantReach)
        send(&s, .albumClose, now: 105)
        let fx = send(&s, tap(s), now: 106)
        let second = s.inner.songs?.token ?? -1
        #expect(second != first && s.innerPage == .loading)
        #expect(fx.contains(.fetchTracks(token: second, playlist: Self.mix)))
        send(&s, .tracksLoaded(token: first, playlist: Self.mix, tracks: Self.songs), now: 107)  // late: dropped
        #expect(s.innerPage == .loading)
    }

    @Test func theBarsPlayOnAnUnreadEntryReadsThenPlaysItsFirstSong() {
        var s = mixInTheMiddle()
        #expect(s.innerBar == nil)
        let fx = send(&s, .barPlay, now: 103)
        let token = s.inner.songs?.token ?? -1
        #expect(fx.contains(.fetchTracks(token: token, playlist: Self.mix)) && s.current == nil)
        send(&s, .tracksLoaded(token: token, playlist: Self.mix, tracks: Self.songs), now: 104)
        #expect(s.current == TrackRef(playlist: Self.mix, track: "m1"))  // m0's file is missing
        #expect(s.stack.map(\.screen) == [.main] && s.inner.picked)  // no Now Playing
    }

    @Test func theBarsPlayWaitsNoMoreWhenAnotherEntryIsInTheMiddle() {
        var s = mixInTheMiddle()
        send(&s, .barPlay, now: 103)
        let token = s.inner.songs?.token ?? -1
        send(&s, .flowTap(index: 0), now: 103.5)
        send(&s, .tracksLoaded(token: token, playlist: Self.mix, tracks: Self.songs), now: 104)
        #expect(s.current == nil && s.tracks(in: Self.mix).count == 2)
    }

    @Test func anUnreadAlbumReadsAsTheFrontsPanelButShowsTheSongsItHas() {
        var s = InnerAlbumsTests.wide()
        let id = s.coverFlowAlbums[0].id
        let fx = send(&s, .flowTap(index: 0), now: 100)
        let token = s.inner.songs?.token ?? -1
        #expect(fx.contains(.fetchTracks(token: token, playlist: id)))
        #expect(s.innerPage == .songs && !s.tracks(in: id).isEmpty)  // from the albums list
    }

    @Test func withNoNetworkTheSongsReadShowsCantReachAfterTheLoadLimit() {
        var s = mixInTheMiddle()
        s.offlineBox.value.path = false  // the phone has no network, and the app already knows it
        s.offlineBox.value.noNetwork = true
        send(&s, tap(s), now: 103)
        send(&s, .tick, now: 103 + AppState.loadLimit - 0.1)
        #expect(s.innerPage == .loading)
        send(&s, .tick, now: 103 + AppState.loadLimit)
        #expect(s.innerPage == .cantReach)
    }

    @Test func anUnfoldCentersThePlaylistSongsLibraryAlbum() {
        // Codex on set #1188: a playlist song's album ID is made from its name and artist, not
        // the library album's ID; F1 centers the library album it joins, as the front's cover tap.
        var s = InnerAlbumsTests.apple()
        let target = "applemusic:album:3"
        let name = s.album(target)?.name ?? ""
        let song = Track(id: "p0", title: "p0", artist: "a", duration: 100, album: Album(id: "applemusic:album:other-name", name: name))
        s.library.append(Playlist(id: Self.mix, name: "Road Mix", tracks: [song]))
        s.loadedTracks.insert(Self.mix)
        s.coverFlowShows = .albumsOnly
        s.current = TrackRef(playlist: Self.mix, track: "p0")
        #expect(!name.isEmpty && s.coverFlowAlbums.contains { $0.id == target })
        send(&s, .screenShape(.wide), now: 100)
        #expect(s.innerAlbum?.id == target)
    }

    @Test func aTapOnTheCenteredCoverDuringAGlideReadsThatEntry() {
        // Codex on #1181: the tap opens the cover under the finger, not the glide's target.
        var s = InnerAlbumsTests.wide()
        s.library.append(Playlist(id: Self.mix, name: "Road Mix", tracks: []))
        s.coverFlowShows = .all
        let i = s.coverFlowAlbums.firstIndex { $0.id == Self.mix } ?? -1
        #expect(i > 0)
        let shown = i - 1  // a cover the strip has not left yet, toward the mix
        if shown != 0 { send(&s, .flowTap(index: shown), now: 100) }  // at rest after 2 s
        send(&s, .flowTap(index: i), now: 102)  // a glide to the mix starts
        let fx = send(&s, .flowTap(index: shown), now: 102.01)  // the centered cover, still the old one
        #expect(s.inner.open && s.innerAlbum?.id == s.coverFlowAlbums[shown].id)
        #expect(!fx.contains(.fetchTracks(token: s.tok, playlist: Self.mix)))
        #expect(s.inner.songs?.list == s.coverFlowAlbums[shown].id)
    }
}
