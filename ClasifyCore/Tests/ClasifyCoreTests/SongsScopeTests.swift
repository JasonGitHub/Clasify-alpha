import Testing
@testable import ClasifyCore

/// CLA-223 (Jason 18:21 JST 12-12): the Settings row Songs, "Library only" (as before) or
/// "All" (the default, Jason 18:23 JST 12-12): the Songs list and Shuffle Songs then use the library songs and every playlist's
/// songs, each once, in title order, as one list (`Playlist.allSongsID`) that the `Library`
/// builds. Apple Music only.
@Suite struct SongsScopeTests {
    func appleMusic(_ scope: SongsScope = .all) -> AppState {
        var s = mainMenu()
        send(&s, .libraryWords(.appleMusic))
        s.songsScope = scope
        return s
    }
    /// Selects the main menu's Shuffle Songs row.
    @discardableResult func shuffleRow(_ s: inout AppState) -> [Effect] {
        s.top.sel = s.rows(for: s.top).firstIndex(of: .shuffleSongs) ?? -1
        return send(&s, .select)
    }
    static let merged = (0..<5).map { Track(id: "applemusic:song:\($0)", title: "S\($0)", artist: "x", duration: 30) }

    @Test func allIsTheDefault() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) allIsTheDefault") }

        #expect(AppState().songsScope == .all && Settings().songsScope == .all)
        var s = mainMenu()
        send(&s, .libraryWords(.appleMusic))
        #expect(s.shuffleTarget == Playlist.allSongsID)
    }

    @Test func libraryOnlyPlaysAsBefore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) libraryOnlyPlaysAsBefore") }

        var s = appleMusic(.libraryOnly)
        #expect(s.shuffleTarget == Playlist.songsID)
        #expect(shuffleRow(&s) == [.fetchTracks(token: 1, playlist: Playlist.songsID)])
    }

    @Test func allReadsTheMergedListOnceAndShufflesIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) allReadsTheMergedListOnceAndShufflesIt") }

        var s = appleMusic()
        #expect(s.shuffleTarget == Playlist.allSongsID)
        #expect(shuffleRow(&s) == [.fetchTracks(token: 1, playlist: Playlist.allSongsID)])
        #expect(s.top.loading && s.listName(Playlist.allSongsID) == "Songs")
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: Self.merged))
        #expect(s.current?.playlist == Playlist.allSongsID && s.shuffle && s.top.screen == .now)
        #expect(s.stack.count == 2 && s.stack[0].screen == .main)  // MENU goes back to the main menu
        #expect(s.tracks(in: Playlist.allSongsID).count == 5)  // Now Playing counts "x of 5"
        // Read: a second Shuffle Songs plays at once.
        send(&s, .menu)
        #expect(shuffleRow(&s).contains { if case .load(_, Playlist.allSongsID, true, _) = $0 { true } else { false } })
    }

    @Test func playWithNothingToResumeShufflesAllToo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playWithNothingToResumeShufflesAllToo") }

        var s = appleMusic()
        #expect(send(&s, .play) == [.fetchTracks(token: 1, playlist: Playlist.allSongsID)])
    }

    @Test func theMergedListIsNeverARowOrACount() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMergedListIsNeverARowOrACount") }

        var s = appleMusic()
        shuffleRow(&s)
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: Self.merged))
        #expect(Playlist.isHidden(Playlist.allSongsID))
        #expect(!s.rows(for: Frame(screen: .playlists)).contains(.playlist(Playlist.allSongsID)))
        #expect(s.albumsList != Playlist.allSongsID)  // Cover Flow groups `albumsList` only
        #expect(s.playlistCount == 0)
    }

    @Test func missingSongsNeverStart() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) missingSongsNeverStart") }

        var s = appleMusic()
        shuffleRow(&s)
        var tracks = Self.merged.map { var t = $0; t.missing = true; return t }
        tracks[3].missing = false
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: tracks))
        #expect(s.current?.track == "applemusic:song:3")
    }

    @Test func offlineShowsTheToastAndReadsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offlineShowsTheToastAndReadsNothing") }

        var s = appleMusic()
        send(&s, .offline(true))
        #expect(shuffleRow(&s) == [])
        #expect(s.current == nil)
    }

    @Test func aStaleReadStartsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStaleReadStartsNothing") }

        var s = appleMusic()
        shuffleRow(&s)
        send(&s, .menu)  // left the loading list
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: Self.merged))
        #expect(s.current == nil && s.top.screen == .main)
    }

    @Test func aFailedReadStaysOnItsScreenAndPlaysNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedReadStaysOnItsScreenAndPlaysNothing") }

        var s = appleMusic()
        shuffleRow(&s)
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: nil))
        #expect(s.current == nil && s.top.error)
    }

    static let refreshMerged = Effect.refreshTracks(playlist: Playlist.allSongsID)

    @Test func newsOfAnotherListMakesTheMergedListReadAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) newsOfAnotherListMakesTheMergedListReadAgain") }

        var s = appleMusic()
        shuffleRow(&s)
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: Self.merged), .menu, .menu)
        #expect(s.readAt[Playlist.allSongsID] != nil)
        send(&s, .playlistsRefreshed([Playlist(id: "applemusic:playlist:new", name: "New", tracks: [])]))
        // Still read (no loading look), but stale: opening Songs shows it and reads it again.
        #expect(s.loadedTracks.contains(Playlist.allSongsID) && s.readAt[Playlist.allSongsID] == -.infinity)
        #expect(songsRow(&s).contains(Self.refreshMerged) && !s.top.loading)
    }

    /// The merged list read, with one playlist "P" (one song) in the library.
    func mergedRead() -> AppState {
        var s = appleMusic()
        s.library.append(Playlist(id: "applemusic:playlist:p", name: "P", tracks: [Self.merged[0]]))
        shuffleRow(&s)
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: Self.merged), .menu)
        #expect(s.loadedTracks.contains(Playlist.allSongsID))
        return s
    }

    /// The playlist list as a reread brings it: each playlist with no songs, as the list read.
    func playlistList(_ s: AppState, renaming: String? = nil) -> [Playlist] {
        s.library.filter { !Playlist.isHidden($0.id) }.map {
            Playlist(id: $0.id, name: $0.id == renaming ? $0.name + " 2" : $0.name, tracks: [])
        }
    }

    /// Repeat work (build 138: 5 playlist rereads in 16 s, all the same): a reread that brings
    /// the same playlist list is no change, so the merged list stays read.
    @Test func aPlaylistRereadWithTheSameListKeepsTheMergedListRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlaylistRereadWithTheSameListKeepsTheMergedListRead") }

        var s = mergedRead()
        let readAt = s.readAt[Playlist.allSongsID]
        s.refreshing.insert(AppState.readKey(.playlists))
        send(&s, .playlistsRefreshed(playlistList(s)))
        #expect(s.readAt[Playlist.allSongsID] == readAt && readAt != nil)
        #expect(!songsRow(&s).contains(Self.refreshMerged))
    }

    @Test func aRenamedPlaylistStillMakesTheMergedListStale() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRenamedPlaylistStillMakesTheMergedListStale") }

        var s = mergedRead()
        s.refreshing.insert(AppState.readKey(.playlists))
        send(&s, .playlistsRefreshed(playlistList(s, renaming: "applemusic:playlist:p")))
        #expect(s.readAt[Playlist.allSongsID] == -.infinity)
    }

    @Test func aPlaylistThatLeftStillMakesTheMergedListStale() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlaylistThatLeftStillMakesTheMergedListStale") }

        var s = mergedRead()
        s.refreshing.insert(AppState.readKey(.playlists))
        send(&s, .playlistsRefreshed(playlistList(s).filter { $0.id != "applemusic:playlist:p" }))
        #expect(s.readAt[Playlist.allSongsID] == -.infinity)
    }

    @Test func aFirstReadOfAnotherListKeepsTheMergedListRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFirstReadOfAnotherListKeepsTheMergedListRead") }

        var s = mergedRead()
        s.artReads["applemusic:playlist:p"] = 7
        send(&s, .artTracksRead(token: 7, playlist: "applemusic:playlist:p", tracks: [Self.merged[0]]))  // main menu covers
        #expect(s.loadedTracks.contains("applemusic:playlist:p") && s.loadedTracks.contains(Playlist.allSongsID))
        #expect(shuffleRow(&s).contains { if case .load(_, Playlist.allSongsID, true, _) = $0 { true } else { false } })  // no loading frame
    }

    @Test func aRefreshWithTheSameSongsKeepsTheMergedListRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRefreshWithTheSameSongsKeepsTheMergedListRead") }

        var s = mergedRead()
        send(&s, .tracksRefreshed(playlist: "applemusic:playlist:p", tracks: [Self.merged[0]]))
        #expect(s.readAt[Playlist.allSongsID] != nil)
        send(&s, .tracksRefreshed(playlist: "applemusic:playlist:p", tracks: nil))  // a failed refresh
        #expect(s.readAt[Playlist.allSongsID] != nil)
    }

    @Test func aRefreshThatChangesAPlaylistMakesTheMergedListStale() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRefreshThatChangesAPlaylistMakesTheMergedListStale") }

        var s = mergedRead()
        send(&s, .menu)  // Now Playing, then the main menu
        send(&s, .tracksRefreshed(playlist: "applemusic:playlist:p", tracks: [Self.merged[0], Self.merged[1]]))
        #expect(s.loadedTracks.contains(Playlist.allSongsID) && s.readAt[Playlist.allSongsID] == -.infinity)
        #expect(songsRow(&s).contains(Self.refreshMerged))
    }

    @Test func theSongsScreenKeepsItsRowsWhenTheMergedListGetsOld() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSongsScreenKeepsItsRowsWhenTheMergedListGetsOld") }

        var s = appleMusic()
        s.library.append(Playlist(id: "applemusic:playlist:p", name: "P", tracks: [Self.merged[0]]))
        songsRow(&s)
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: Self.merged))
        let rows = s.rows(for: s.top)
        // On screen, it keeps its rows and reads again at once (`Library.reread` reads each list).
        #expect(send(&s, .tracksRefreshed(playlist: "applemusic:playlist:p", tracks: [Self.merged[1]])).contains(Self.refreshMerged))
        #expect(s.top.screen == .tracks(playlist: Playlist.allSongsID) && !s.top.loading && s.rows(for: s.top) == rows)
    }

    @Test func aLibraryStaleWhileTheMergedListShowsReadsItAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLibraryStaleWhileTheMergedListShowsReadsItAgain") }

        var s = appleMusic()
        songsRow(&s)
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: Self.merged))
        #expect(send(&s, .libraryStale).contains(Self.refreshMerged))
        #expect(s.loadedTracks.contains(Playlist.allSongsID) && !s.top.loading)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: Array(Self.merged.prefix(2))))
        #expect(s.rows(for: s.top).count == 2)
    }

    @Test func theRowIsAfterRepeatOnAppleMusicOnlyAndCycles() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRowIsAfterRepeatOnAppleMusicOnlyAndCycles") }

        var s = appleMusic(.libraryOnly)
        let rows = s.rows(for: Frame(screen: .settings))
        #expect(rows.firstIndex(of: .songsScope) == rows.firstIndex(of: .repeatMode).map { $0 + 1 })
        var settings = Frame(screen: .settings)
        settings.sel = rows.firstIndex(of: .songsScope) ?? -1
        s.stack.append(settings)
        send(&s, .select)
        #expect(s.songsScope == .all)
        send(&s, .select)
        #expect(s.songsScope == .libraryOnly)
        #expect(!mainMenu().rows(for: Frame(screen: .settings)).contains(.songsScope))  // Spotify
        var local = mainMenu()
        send(&local, .libraryWords(.local))
        #expect(!local.rows(for: Frame(screen: .settings)).contains(.songsScope))  // On This Mac
    }

    @Test func allOnSpotifyPlaysLikedSongsAsBefore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) allOnSpotifyPlaysLikedSongsAsBefore") }

        var s = mainMenu()
        s.songsScope = .all  // set on Apple Music, then a switch to Spotify
        #expect(s.shuffleTarget == Playlist.likedSongsID)
    }

    @Test func theSettingIsSavedAndRestored() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSettingIsSavedAndRestored") }

        let store = FakeSettings()
        var s = appleMusic()
        s.settings.save(to: store)
        #expect(store.values["settings.songs"] == "All")
        #expect(Settings(from: store).songsScope == .all)
        #expect(Settings(from: FakeSettings()).songsScope == .all)  // absent: All (Jason 18:23 JST 12-12)
        s.songsScope = .libraryOnly
        s.settings.save(to: store)
        #expect(store.values["settings.songs"] == "Library only")
        s.settings = Settings(from: FakeSettings())
        #expect(s.songsScope == .all)
        s.settings = Settings(from: store)
        #expect(s.songsScope == .libraryOnly)
    }

    /// Selects the main menu's Songs row.
    @discardableResult func songsRow(_ s: inout AppState) -> [Effect] {
        s.top.sel = s.rows(for: s.top).firstIndex(of: .songs) ?? -1
        return send(&s, .select)
    }

    @Test func theSongsRowOpensTheLibrarySongsWithLibraryOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSongsRowOpensTheLibrarySongsWithLibraryOnly") }

        var s = appleMusic(.libraryOnly)
        #expect(songsRow(&s) == [.fetchTracks(token: 1, playlist: Playlist.songsID)])
        #expect(s.top.screen == .tracks(playlist: Playlist.songsID))
    }

    @Test func theSongsRowOpensTheMergedListWithAll() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSongsRowOpensTheMergedListWithAll") }

        var s = appleMusic()
        #expect(songsRow(&s) == [.fetchTracks(token: 1, playlist: Playlist.allSongsID)])
        #expect(s.top.screen == .tracks(playlist: Playlist.allSongsID) && s.listName(Playlist.allSongsID) == "Songs")
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: Self.merged))
        #expect(s.rows(for: s.top) == Self.merged.map { .track($0.id) })  // the order the `Library` gives
        s.top.sel = 2
        send(&s, .select)  // a song plays in the merged list, so Next and Prev follow it
        #expect(s.current == TrackRef(playlist: Playlist.allSongsID, track: "applemusic:song:2"))
    }

    @Test func theMergedListIsInTheSongsListsTitleOrder() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMergedListIsInTheSongsListsTitleOrder") }

        // The `Library` adds the playlists' songs after the library's, then sorts by title, as Songs.
        let library = [Track(id: "a", title: "Banana", artist: "", duration: 1), Track(id: "b", title: "apple", artist: "", duration: 1)]
        let playlistOnly = [Track(id: "c", title: "Cherry", artist: "", duration: 1), Track(id: "d", title: "Avocado", artist: "", duration: 1)]
        #expect(Track.titleOrder(library + playlistOnly).map(\.id) == ["b", "d", "a", "c"])
    }

    @Test func searchStaysOnTheLibrarySongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) searchStaysOnTheLibrarySongs") }

        var s = appleMusic()
        shuffleRow(&s)
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: Self.merged))
        #expect(Search.songs(in: s).isEmpty)  // the merged list's songs are found in their own lists only
    }

    @Test func changingTheSettingWhilePlayingKeepsTheSongPlaying() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) changingTheSettingWhilePlayingKeepsTheSongPlaying") }

        var s = appleMusic()
        shuffleRow(&s)
        send(&s, .tracksLoaded(token: 1, playlist: Playlist.allSongsID, tracks: Self.merged))
        let playing = s.current
        var settings = Frame(screen: .settings)
        settings.sel = s.rows(for: settings).firstIndex(of: .songsScope) ?? -1
        s.stack.append(settings)
        #expect(send(&s, .select) == [] && s.songsScope == .libraryOnly)  // All to Library only
        #expect(s.current == playing && s.current?.playlist == Playlist.allSongsID)
        send(&s, .menu, .menu)  // Settings, then Now Playing
        #expect(s.top.screen == .main && s.current == playing)
        #expect(songsRow(&s) == [.fetchTracks(token: s.tok, playlist: Playlist.songsID)])  // the new setting
    }
}
