import Testing
@testable import ClasifyCore

/// CLA-259 (Jason 19:41 JST 12-13): the Settings row Artists, "My Songs" (the default, as
/// before) or "Popular": an artist then opens and plays as its popular songs from the catalog
/// (`Playlist.popularArtistID`). Apple Music only; hidden when the account can't play catalog songs.
@Suite struct ArtistShowsTests {
    static let queen = "applemusic:artist:r.1"
    static let popular = Playlist.popularArtistID(queen)
    static let hits = (0..<3).map { Track(id: "applemusic:song:hit\($0)", title: "Hit \($0)", artist: "Queen", duration: 200) }

    /// Apple Music's Artists list with Queen selected, read with token `s.tok`.
    func onArtists(_ shows: ArtistShows = .popular, catalogPlays: Bool = true) -> AppState {
        var s = mainMenu()
        send(&s, .libraryWords(.appleMusic))
        s.catalogPlays = catalogPlays
        s.artistShows = shows
        s.top.sel = s.rows(for: s.top).firstIndex(of: .artists) ?? -1
        send(&s, .select)
        send(&s, .artistsLoaded(token: s.tok, artists: [Playlist(id: Self.queen, name: "Queen", tracks: [])]))
        #expect(s.top.screen == .artists && s.rows(for: s.top)[s.top.sel] == .artist(Self.queen))
        return s
    }
    func settingsRows(_ s: AppState) -> [Row] { s.rows(for: Frame(screen: .settings)) }

    @Test func mySongsIsTheDefaultAndOpensTheArtistsOwnSongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) mySongsIsTheDefaultAndOpensTheArtistsOwnSongs") }

        #expect(AppState().artistShows == .mySongs && Settings().artistShows == .mySongs)
        var s = onArtists(.mySongs)
        #expect(send(&s, .select) == [.fetchTracks(token: s.tok, playlist: Self.queen)])
    }

    @Test func popularOpensThePopularListUnderTheArtistsName() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) popularOpensThePopularListUnderTheArtistsName") }

        var s = onArtists()
        #expect(send(&s, .select) == [.fetchTracks(token: s.tok, playlist: Self.popular)])
        send(&s, .tracksLoaded(token: s.tok, playlist: Self.popular, tracks: Self.hits))
        #expect(s.top.screen == .tracks(playlist: Self.popular) && s.listName(Self.popular) == "Queen")
        #expect(s.rows(for: s.top) == Self.hits.map { .track($0.id) })
    }

    /// The queue is the shown list: a press on a song loads it in the popular list's context,
    /// which the player reads as the same kept songs (`AppleMusicReads.popularArtist`).
    @Test func playFromThePopularScreenQueuesTheShownSongsInOrder() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playFromThePopularScreenQueuesTheShownSongsInOrder") }

        var s = onArtists()
        send(&s, .select)
        send(&s, .tracksLoaded(token: s.tok, playlist: Self.popular, tracks: Self.hits))
        send(&s, .wheel(1))
        let fx = send(&s, .select)
        #expect(fx.contains(.load(trackID: Self.hits[1].id, context: Self.popular, autoplay: true, generation: 1)))
        #expect(s.tracks(in: Self.popular).map(\.id) == Self.hits.map(\.id))
        // Play on the Artists row starts the same list, from its first song.
        var row = onArtists()
        #expect(send(&row, .play) == [.fetchTracks(token: row.tok, playlist: Self.popular)])
        let start = send(&row, .tracksLoaded(token: row.tok, playlist: Self.popular, tracks: Self.hits))
        #expect(start.contains(.load(trackID: Self.hits[0].id, context: Self.popular, autoplay: true, generation: 1)))
    }

    /// CLA-395 (P3, Jason "ok" 01:27 JST 12-22): offline with downloaded music only, Popular
    /// would read the catalog and end in "Can't reach". The artist opens and plays its own
    /// downloaded songs; the setting stays Popular, so back online it counts again.
    @Test func offlineAnArtistOpensAndPlaysItsOwnSongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offlineAnArtistOpensAndPlaysItsOwnSongs") }

        var s = onArtists()
        s.platform = .phone
        s.offlineSetting = true
        send(&s, .downloadedRead(DownloadedSet(songs: ["applemusic:song:mine"], artists: [Self.queen])))
        #expect(s.downloadedOnly && s.artistShows == .popular && s.artistsOpenPopular)
        s.top.sel = s.rows(for: s.top).firstIndex(of: .artist(Self.queen)) ?? -1
        #expect(s.artistList(Self.queen) == Self.queen)
        var play = s
        #expect(send(&s, .select) == [.fetchTracks(token: s.tok, playlist: Self.queen)])
        #expect(send(&play, .play) == [.fetchTracks(token: play.tok, playlist: Self.queen)])
        // Back online (the row Off): Popular again at the next open.
        s.offlineSetting = false
        #expect(!s.downloadedOnly && s.artistList(Self.queen) == Self.popular)
    }

    /// Codex on #770: Search finds library songs only, never the catalog's popular songs.
    @Test func searchLeavesThePopularSongsOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) searchLeavesThePopularSongsOut") }

        var s = onArtists()
        send(&s, .select)
        send(&s, .tracksLoaded(token: s.tok, playlist: Self.popular, tracks: Self.hits))
        #expect(Search.songs(in: s).isEmpty)
    }

    @Test func anOldPopularListIsReadAgainAtTheNextOpen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOldPopularListIsReadAgainAtTheNextOpen") }

        var s = onArtists()
        send(&s, .select)
        send(&s, .tracksLoaded(token: s.tok, playlist: Self.popular, tracks: Self.hits), .menu)
        #expect(send(&s, .select, now: 100 + staleAfter + 1).contains(.refreshTracks(playlist: Self.popular)))
    }

    @Test func theRowIsAfterCoverFlowOnAppleMusicOnlyAndCycles() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRowIsAfterCoverFlowOnAppleMusicOnlyAndCycles") }

        var s = onArtists(.mySongs)
        let rows = settingsRows(s)
        #expect(rows.firstIndex(of: .artistShows) == rows.firstIndex(of: .coverFlowShows).map { $0 + 1 })
        var settings = Frame(screen: .settings)
        settings.sel = rows.firstIndex(of: .artistShows) ?? -1
        s.stack.append(settings)
        send(&s, .select)
        #expect(s.artistShows == .popular && s.settings.artistShows == .popular)
        send(&s, .select)
        #expect(s.artistShows == .mySongs)
        #expect(!settingsRows(mainMenu()).contains(.artistShows))  // Spotify
        var local = mainMenu()
        send(&local, .libraryWords(.local))
        #expect(!settingsRows(local).contains(.artistShows))  // On This Mac
    }

    @Test func withNoCatalogTheRowHidesAndArtistsOpenAsMySongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withNoCatalogTheRowHidesAndArtistsOpenAsMySongs") }

        var s = onArtists(.popular, catalogPlays: false)
        #expect(!settingsRows(s).contains(.artistShows) && s.artistShows == .popular)  // the saved value stays
        #expect(send(&s, .select) == [.fetchTracks(token: s.tok, playlist: Self.queen)])
        s.catalogPlays = true  // a later login that plays catalog songs
        #expect(settingsRows(s).contains(.artistShows) && s.artistList(Self.queen) == Self.popular)
    }

    /// Codex on #770: only the login or restore that runs now sets it; a late one is dropped.
    @Test func onlyTheRunningAttemptSetsCatalogPlays() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyTheRunningAttemptSetsCatalogPlays") }

        var s = onArtists()
        send(&s, .catalogPlays(false, token: s.authAttempt))  // no restore runs
        #expect(s.catalogPlays)
        s.restoring = true; s.authAttempt += 1
        send(&s, .catalogPlays(false, token: s.authAttempt - 1))  // an older attempt
        #expect(s.catalogPlays)
        send(&s, .catalogPlays(false, token: s.authAttempt))
        #expect(!s.catalogPlays)
    }

    @Test func theSettingIsSavedAndRestored() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSettingIsSavedAndRestored") }

        let store = FakeSettings()
        #expect(Settings(from: store).artistShows == .mySongs)  // absent: My songs
        var s = onArtists()
        s.settings.save(to: store)
        #expect(store.values["settings.artists"] == "Popular" && Settings(from: store).artistShows == .popular)
        s.settings = Settings(from: FakeSettings())
        #expect(s.artistShows == .mySongs)
    }
}
