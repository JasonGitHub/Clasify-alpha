import Testing
@testable import ClasifyCore

/// CLA-429: a song only in Favorite Songs gets its album from the read of the All list (#1349).
/// When that read failed at launch, the read-ahead skips the list (`ReadAheadState.skipped`), and
/// Now Playing's cover took no tap until Albums, Artists or Cover Flow was opened. Now Playing
/// asks for the list again when it opens: once each time, and never where it is not needed.
@Suite struct CoverTapAllRetryTests {
    typealias F = FavoritesAlbumsTests
    typealias A = AlbumsFromAllTests
    static let all = Playlist.allSongsID, liked = Playlist.likedSongsID

    /// The phone's main menu after the launch reads: Favorite Songs is in and its song plays; the
    /// All list's launch read answered `answer` (nil: it failed).
    func launched(all answer: [Track]?) throws -> AppState {
        var s = F().state(allRead: false)
        s.words.coverOpensAlbum = true
        s.playlistsLoaded = true; s.artistsLoaded = true
        let token = try #require(allRead(send(&s, .tick, now: 100)), "the launch reads the All list")
        send(&s, .artTracksRead(token: token, playlist: Self.all, tracks: answer), now: 101)
        #expect(s.readAheadBox.value.skipped.contains(Self.all) == (answer == nil))
        s.current = TrackRef(playlist: Self.liked, track: F.onlyFavorite.id); s.isPlaying = true
        return s
    }

    /// The token of the All list's read in `fx`.
    func allRead(_ fx: [Effect]) -> Int? {
        for case .readArtTracks(let token, Self.all) in fx { return token }
        return nil
    }

    /// Now Playing opens from the main menu's Now Playing row.
    func openNow(_ s: inout AppState, now: Double) -> [Effect] {
        s.stack[0].sel = s.rows(for: s.stack[0]).firstIndex(of: .nowPlaying) ?? -1
        let fx = send(&s, .select, now: now)
        #expect(s.top.screen == .now)
        return fx
    }

    @Test func nowPlayingReadsTheFailedListAgainAndTheCoverTakesTheTap() throws {
        var s = try launched(all: nil)
        let token = try #require(allRead(openNow(&s, now: 110)), "no new read of the All list")
        #expect(s.coverTapAlbum == nil)  // not before its answer
        send(&s, .artTracksRead(token: token, playlist: Self.all, tracks: A.all), now: 111)
        #expect(s.coverTapAlbum?.id == F.etudes.id && s.top.screen == .now)
        send(&s, .nowCoverTap, now: 112)
        #expect(s.stack.map(\.screen) == [.main, .coverFlow, .albumPanel(album: F.etudes.id), .now])
    }

    @Test func aSecondFailureIsNoLoop() throws {
        var s = try launched(all: nil)
        let token = try #require(allRead(openNow(&s, now: 110)))
        var fx = send(&s, .artTracksRead(token: token, playlist: Self.all, tracks: nil), now: 111)
        for t in 112..<240 { fx += send(&s, .tick, now: Double(t)) }
        #expect(allRead(fx) == nil, "read again while Now Playing stays open")
        // The next open tries once more.
        #expect(allRead(send(&s, .menu, now: 240)) == nil && s.top.screen == .main)
        #expect(allRead(openNow(&s, now: 241)) != nil)
    }

    @Test func noSecondReadWhileOneRuns() throws {
        var s = try launched(all: nil)
        #expect(allRead(openNow(&s, now: 110)) != nil)
        send(&s, .menu, now: 111)
        #expect(allRead(openNow(&s, now: 112)) == nil)
    }

    @Test func noReadOfflineOrWhenTheListIsInOrWithLibraryOnly() throws {
        var offline = try launched(all: nil)
        offline.offline = true
        #expect(allRead(openNow(&offline, now: 110)) == nil)
        var there = try launched(all: A.all)
        let fx = openNow(&there, now: 110)
        #expect(allRead(fx) == nil && !fx.contains(.refreshTracks(playlist: Self.all)))
        #expect(there.coverTapAlbum?.id == F.etudes.id)
        var library = try launched(all: nil)
        library.songsScope = .libraryOnly
        #expect(allRead(openNow(&library, now: 110)) == nil)
    }

    /// The Mac has no read-ahead, so Now Playing reads nothing there, as before.
    @Test func theMacReadsNothing() {
        var s = A().state(allRead: false)
        s.current = TrackRef(playlist: Playlist.libraryID, track: A.library[0].id)
        #expect(allRead(openNow(&s, now: 110)) == nil)
    }
}
