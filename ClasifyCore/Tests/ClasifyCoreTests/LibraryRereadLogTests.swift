import Testing
@testable import ClasifyCore

/// CLA-381 (proof only, no behavior change): today every library change notice of the same
/// account rereads every list that is read, also when nothing changed; and the play log line
/// that says what one reread cost and whether it found a change.
@Suite struct LibraryRereadLogTests {
    static let all = Playlist.allSongsID
    static let songs = (0..<5).map { Track(id: "applemusic:song:\($0)", title: "Song \($0)", artist: "x", duration: 30) }
    static let lists = [Playlist(id: "applemusic:playlist:p1", name: "Road Trip", tracks: []),
                        Playlist(id: "applemusic:playlist:p2", name: "Gym", tracks: [])]

    /// Apple Music, the playlist list read, and the merged All list read and on screen.
    static func shown() -> AppState {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.library.append(contentsOf: lists)
        s.playlistsLoaded = true; s.readAt[AppState.readKey(.playlists)] = 900
        s.library.append(Playlist(id: all, name: "", tracks: songs))
        s.loadedTracks.insert(all); s.readAt[all] = 900
        s.stack = [Frame(screen: .main), Frame(screen: .tracks(playlist: all))]
        return s
    }

    func step(_ s: inout AppState, _ log: inout LibraryRereadLog, _ action: Action, now: Double) -> String? {
        let before = s
        let effects = send(&s, action, now: now)
        return log.step(action, from: before, effects: effects, now: now)
    }

    // MARK: Today's behavior (pinned)

    /// Every notice of the same account asks for a reread: the step never sees the playlists.
    @Test func todayEverySameAccountNoticeAsksForAReread() {
        #expect(LibrarySyncReread().step(.same, libraryChanged: true, at: 100) == .now)
        var reread = LibrarySyncReread()
        reread.ran(at: 100)
        #expect(reread.step(.same, libraryChanged: true, at: 131) == .now)  // a song later: again
    }

    /// The reread reads the playlist list and the list on screen (here All: every playlist's
    /// songs in the app), even when the library is the same as before.
    @Test func todayASameLibraryStillRereadsThePlaylistListAndTheShownList() {
        var s = Self.shown()
        let effects = send(&s, .libraryStale, now: 1000)
        let reads = effects.filter {
            switch $0 {
            case .refreshPlaylists, .refreshTracks, .readArtTracks: true
            default: false
            }
        }
        #expect(reads.count == 2 && reads.contains(.refreshPlaylists) && reads.contains(.refreshTracks(playlist: Self.all)), "\(effects)")
    }

    // MARK: The play log line

    @Test func aRereadThatFindsNoChangeSaysSo() {
        var s = Self.shown(), log = LibraryRereadLog()
        #expect(step(&s, &log, .libraryStale, now: 1000) == nil)
        #expect(step(&s, &log, .playlistsRefreshed(Self.lists), now: 1000.25) == nil)  // All still out
        let line = step(&s, &log, .tracksRefreshed(playlist: Self.all, tracks: Self.songs), now: 1001.7)
        #expect(line == "library reread: 2 reads, playlists 2 -> 2, songs 5 -> 5, changed no, 1700 ms")
    }

    @Test func aNewPlaylistIsAChange() {
        var s = Self.shown(), log = LibraryRereadLog()
        _ = step(&s, &log, .libraryStale, now: 1000)
        let more = Self.lists + [Playlist(id: "applemusic:playlist:p3", name: "New", tracks: [])]
        _ = step(&s, &log, .tracksRefreshed(playlist: Self.all, tracks: Self.songs), now: 1000.3)
        let line = step(&s, &log, .playlistsRefreshed(more), now: 1000.5)
        #expect(line == "library reread: 2 reads, playlists 2 -> 3, songs 5 -> 5, changed yes, 500 ms")
    }

    @Test func aRenamedPlaylistIsAChange() {
        var s = Self.shown(), log = LibraryRereadLog()
        _ = step(&s, &log, .libraryStale, now: 1000)
        _ = step(&s, &log, .tracksRefreshed(playlist: Self.all, tracks: Self.songs), now: 1000.1)
        let renamed = [Self.lists[0], Playlist(id: "applemusic:playlist:p2", name: "Gym 2", tracks: [])]
        #expect(step(&s, &log, .playlistsRefreshed(renamed), now: 1000.2)?.contains("changed yes") == true)
    }

    @Test func aSongAddedToAPlaylistIsAChange() {
        var s = Self.shown(), log = LibraryRereadLog()
        _ = step(&s, &log, .libraryStale, now: 1000)
        _ = step(&s, &log, .playlistsRefreshed(Self.lists), now: 1000.1)
        let more = Self.songs + [Track(id: "applemusic:song:9", title: "Song 9", artist: "x", duration: 30)]
        let line = step(&s, &log, .tracksRefreshed(playlist: Self.all, tracks: more), now: 1000.9)
        #expect(line == "library reread: 2 reads, playlists 2 -> 2, songs 5 -> 6, changed yes, 900 ms")
    }

    @Test func aFailedReadIsCounted() {
        var s = Self.shown(), log = LibraryRereadLog()
        _ = step(&s, &log, .libraryStale, now: 1000)
        _ = step(&s, &log, .playlistsRefreshed(nil), now: 1000.1)
        let line = step(&s, &log, .tracksRefreshed(playlist: Self.all, tracks: Self.songs), now: 1000.2)
        #expect(line == "library reread: 2 reads, playlists 2 -> 2, songs 5 -> 5, 1 failed, changed no, 200 ms")
    }

    /// A notice that started no read (no list read yet): the line comes at once.
    @Test func aNoticeWithNoReadGivesALineAtOnce() {
        var log = LibraryRereadLog()
        #expect(log.step(.libraryStale, from: AppState(platform: .phone), effects: [], now: 1000) == "library reread: 0 reads, changed no, 0 ms")
    }

    /// Codex on #1311: a second notice while the reads run joins the same reread, and its
    /// answers then read their lists again (`readAgainIfOld`). The line waits for those reads,
    /// and a change that only the second reads bring shows as a change.
    @Test func aSecondNoticeWaitsForTheReadsItStartsAgain() {
        var s = Self.shown(), log = LibraryRereadLog()
        _ = step(&s, &log, .libraryStale, now: 1000)
        #expect(step(&s, &log, .libraryStale, now: 1000.5) == nil)
        #expect(step(&s, &log, .playlistsRefreshed(Self.lists), now: 1001) == nil)  // read again
        #expect(step(&s, &log, .tracksRefreshed(playlist: Self.all, tracks: Self.songs), now: 1002) == nil)  // read again
        #expect(s.refreshing.contains(Self.all) && s.refreshing.contains(AppState.readKey(.playlists)))
        #expect(step(&s, &log, .playlistsRefreshed(Self.lists), now: 1003) == nil)
        let more = Self.songs + [Track(id: "applemusic:song:9", title: "Song 9", artist: "x", duration: 30)]
        let line = step(&s, &log, .tracksRefreshed(playlist: Self.all, tracks: more), now: 1004)
        #expect(line == "library reread: 4 reads, 2 notices, playlists 2 -> 2, songs 5 -> 6, changed yes, 4000 ms")
    }

    /// Codex on #1311 (round 2): both reads already run (an `.activated` reread) when the notice
    /// comes, so it starts none. The reread waits for their answers and the reads they start again.
    @Test func aNoticeDuringRunningReadsWaitsForTheirReadsAgain() {
        var s = Self.shown(), log = LibraryRereadLog()
        s.refreshing = [AppState.readKey(.playlists), Self.all]
        #expect(step(&s, &log, .libraryStale, now: 1000) == nil)
        #expect(step(&s, &log, .playlistsRefreshed(Self.lists), now: 1001) == nil)
        #expect(step(&s, &log, .tracksRefreshed(playlist: Self.all, tracks: Self.songs), now: 1002) == nil)
        #expect(step(&s, &log, .playlistsRefreshed(Self.lists), now: 1003) == nil)
        let more = Self.songs + [Track(id: "applemusic:song:9", title: "Song 9", artist: "x", duration: 30)]
        let line = step(&s, &log, .tracksRefreshed(playlist: Self.all, tracks: more), now: 1004)
        #expect(line == "library reread: 4 reads, playlists 2 -> 2, songs 5 -> 6, changed yes, 4000 ms")
    }

    /// Answers that the notice did not ask for give no line.
    @Test func otherReadsGiveNoLine() {
        var s = Self.shown(), log = LibraryRereadLog()
        #expect(step(&s, &log, .playlistsRefreshed(Self.lists), now: 1000) == nil)
        #expect(step(&s, &log, .tracksRefreshed(playlist: Self.all, tracks: Self.songs), now: 1000) == nil)
    }

    /// A reread whose reads never came back (a sign-out) is forgotten at the next notice.
    @Test func aStuckRereadIsDroppedAtTheNextNotice() {
        var s = Self.shown(), log = LibraryRereadLog()
        let late = 1000.0
        _ = step(&s, &log, .libraryStale, now: late - LibraryRereadLog.dropAfter - 1)  // never answered
        var t = Self.shown()
        let lines = [
            step(&t, &log, .libraryStale, now: late),
            step(&t, &log, .playlistsRefreshed(Self.lists), now: late + 0.2),
            step(&t, &log, .tracksRefreshed(playlist: Self.all, tracks: Self.songs), now: late + 0.5),
        ]
        #expect(lines == [nil, nil, "library reread: 2 reads, playlists 2 -> 2, songs 5 -> 5, changed no, 500 ms"])
    }

    /// Counts and milliseconds only: no list name, song name or ID.
    @Test func theLineHoldsNoNamesOrIDs() {
        var s = Self.shown(), log = LibraryRereadLog()
        _ = step(&s, &log, .libraryStale, now: 1000)
        _ = step(&s, &log, .playlistsRefreshed(Self.lists), now: 1000.1)
        let line = step(&s, &log, .tracksRefreshed(playlist: Self.all, tracks: Self.songs), now: 1000.2) ?? ""
        for word in ["applemusic:", "Road Trip", "Gym", "Song "] { #expect(!line.contains(word), "\(line)") }
    }
}
