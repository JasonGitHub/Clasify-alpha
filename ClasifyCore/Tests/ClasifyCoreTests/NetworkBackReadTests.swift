import Testing
@testable import ClasifyCore

/// CLA-367 (Codex on #982): the network came back (`.libraryStale`) while a list's first read
/// still ran. Its answer may have skipped the catalog covers, so it shows, but it is not fresh:
/// the list reads again at once, as a background reread that ran then does (CLA-274).
@Suite struct NetworkBackReadTests {
    static let song = Track(id: "s1", title: "s1", artist: "x", duration: 100,
                            album: Album(id: "applemusic:album:a", name: "A", artist: "x"), number: 1)

    @Test func aFirstReadThatRanWhenTheNetworkCameBackReadsAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFirstReadThatRanWhenTheNetworkCameBackReadsAgain") }

        var s = mainMenu()
        send(&s, .libraryWords(.appleMusic))
        send(&s, .wheel(3), .select)  // Albums: its first read runs
        #expect(s.top.loading)
        send(&s, .libraryStale)
        let fx = send(&s, .tracksLoaded(token: s.top.token, playlist: Playlist.libraryID, tracks: [Self.song]))
        #expect(!s.top.loading && s.tracks(in: Playlist.libraryID).map(\.id) == ["s1"])  // the answer shows
        #expect(fx.contains(.refreshTracks(playlist: Playlist.libraryID)))  // and reads again
    }

    @Test func aFirstReadWithNoNetworkReturnStaysFresh() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFirstReadWithNoNetworkReturnStaysFresh") }

        var s = mainMenu()
        send(&s, .libraryWords(.appleMusic))
        send(&s, .wheel(3), .select)
        let fx = send(&s, .tracksLoaded(token: s.top.token, playlist: Playlist.libraryID, tracks: [Self.song]))
        #expect(!fx.contains(.refreshTracks(playlist: Playlist.libraryID)))
    }
    /// CTO on #982: the All list's quiet read for Cover Flow's outside albums (CLA-250, CLA-335)
    /// ran when the network came back. Cover Flow reads its own list again, so the All list must
    /// read again too, or its albums keep no covers while Cover Flow shows.
    @Test func theAllReadForCoverFlowReadsAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAllReadForCoverFlowReadsAgain") }

        let all = Playlist.allSongsID
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.coverFlowShows = .albumsOnly
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: [Self.song]))
        s.loadedTracks.insert(Playlist.libraryID); s.readAt[Playlist.libraryID] = 100
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        #expect(s.albumsHaveAll)
        s.artTok = 7; s.artReads[all] = 7
        send(&s, .libraryStale, now: 1000)
        // A real clock (seconds since 2001): a list with no read time is older than `staleAfter`.
        let fx = send(&s, .artTracksRead(token: 7, playlist: all, tracks: [Self.song]), now: 1001)
        #expect(s.loadedTracks.contains(all))  // the answer is kept
        #expect(fx.contains(.refreshTracks(playlist: all)))  // and the All list reads again
    }
    /// Codex on #982: the All list was read before (offline, with no covers), and Albums or
    /// Cover Flow shows. The network comes back: the All list reads again too, not only the
    /// list on screen, or its playlist-only albums keep no covers.
    @Test func aReadAllListReadsAgainWhenCoverFlowShows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReadAllListReadsAgainWhenCoverFlowShows") }

        let all = Playlist.allSongsID
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.coverFlowShows = .albumsOnly
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: [Self.song]))
        s.loadedTracks.insert(Playlist.libraryID); s.readAt[Playlist.libraryID] = 900
        s.library.append(Playlist(id: all, name: "", tracks: [Self.song]))
        s.loadedTracks.insert(all); s.readAt[all] = 900
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        let fx = send(&s, .libraryStale, now: 1000)
        #expect(fx.contains(.refreshTracks(playlist: all)))
        // CTO on #982: `.libraryStale` again while that read runs (a library change soon after)
        // starts no second All read: `refreshing` holds it.
        let again = send(&s, .libraryStale, now: 1001)
        #expect(!again.contains(.refreshTracks(playlist: all)) && s.refreshing.contains(all))
    }
    /// Codex on #982 (round 3): an All background reread that a second `.libraryStale` marked
    /// stale ends: All reads once more, as the quiet All read does.
    @Test func aStaleAllRereadReadsAgainWhenItEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStaleAllRereadReadsAgainWhenItEnds") }

        let all = Playlist.allSongsID
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.coverFlowShows = .albumsOnly
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: [Self.song]))
        s.loadedTracks.insert(Playlist.libraryID); s.readAt[Playlist.libraryID] = 900
        s.library.append(Playlist(id: all, name: "", tracks: [Self.song]))
        s.loadedTracks.insert(all); s.readAt[all] = 900
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        send(&s, .libraryStale, now: 1000)  // All rereads
        send(&s, .libraryStale, now: 1001)  // the network came back again during it
        let fx = send(&s, .tracksRefreshed(playlist: all, tracks: [Self.song]), now: 1002)
        #expect(fx.contains(.refreshTracks(playlist: all)))
    }
}
