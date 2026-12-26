import Foundation
import Testing
@testable import ClasifyCore

/// #1312: the iPhone About's Songs, Albums and Playlists counts. Each is the number of rows its
/// own list screen shows, from the state only (CTO 12-24: no read starts, the same numbers).
@Suite struct AboutCountsTests {
    /// 6 songs on 3 albums.
    static let songs: [Track] = (0..<6).map {
        Track(id: "spotify:track:c\($0)", title: "Song \($0)", artist: "Band", duration: 100,
              album: Album(id: "spotify:album:a\($0 % 3)", name: "Album \($0 % 3)", artist: "Band"))
    }

    static func phoneMenu() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        return s
    }

    static func isRead(_ effect: Effect) -> Bool {
        switch effect {
        case .fetchPlaylists, .fetchTracks, .fetchArtists, .refreshTracks, .readArtTracks, .prefetch: true
        default: false
        }
    }

    @Test func listsNotReadYetHaveNoCount() {
        #expect(Self.phoneMenu().aboutCounts == AboutCounts(songs: nil, albums: nil, playlists: nil))
    }

    @Test func eachCountIsTheNumberOfRowsItsListShows() {
        var s = Self.phoneMenu()
        // Playlists: the screen opens and its read answers.
        send(&s, .wheel(1), .select)
        send(&s, .playlistsLoaded(token: s.top.token, playlists: [focusInfo]))
        #expect(s.top.screen == .playlists)
        let playlists = s.rows(for: s.top).count
        #expect(playlists > 0 && s.aboutCounts.playlists == playlists)
        // Albums: its list (`albumsList`) is read, as the Albums row reads it.
        send(&s, .menu)
        s.top.sel = s.rows(for: s.top).firstIndex(of: .albums) ?? -1
        send(&s, .select)
        send(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: Self.songs))
        #expect(s.top.screen == .albums)
        let albums = s.rows(for: s.top).count
        #expect(albums > 0 && s.aboutCounts.albums == albums)
        // Songs: the list that the main menu's Songs row opens (`shuffleTarget`).
        let songs = s.rows(for: Frame(screen: .tracks(playlist: s.shuffleTarget))).count
        #expect(s.isLoaded(.tracks(playlist: s.shuffleTarget)) == (s.aboutCounts.songs != nil))
        if s.aboutCounts.songs != nil { #expect(s.aboutCounts.songs == songs) }
    }

    /// CTO 12-24: a row that is no item never adds one; each count takes its own kind only.
    @Test func onlyItemRowsCount() {
        let rows: [Row] = [.shuffle, .shuffleSongs, .songs, .albums, .playlists, .likedSongs, .nowPlaying,
                           .playlist(Playlist.likedSongsID), .playlist("p1"), .album("a1"), .track("t1"), .track("t2"), .artist("r1")]
        #expect(AboutCounts.items(rows, .playlist) == 2)  // Favorite Songs is a playlist row, as on the screen
        #expect(AboutCounts.items(rows, .album) == 1)
        #expect(AboutCounts.items(rows, .song) == 2)
        #expect(AboutCounts.items([], .song) == 0)
    }

    /// On Apple Music the Playlists screen shows Favorite Songs first; About counts it with the others.
    @Test func favoriteSongsCountsAsAPlaylistAsTheScreenShowsIt() {
        var s = Self.phoneMenu()
        s.words = .appleMusic
        send(&s, .wheel(1), .select)
        send(&s, .playlistsLoaded(token: s.top.token, playlists: [focusInfo]))
        #expect(s.top.screen == .playlists)
        let rows = s.rows(for: s.top)
        #expect(rows.first == .playlist(Playlist.likedSongsID))
        #expect(s.aboutCounts.playlists == rows.count && rows.count == 2)
    }

    @Test func openingAboutStartsNoRead() {
        var s = Self.phoneMenu()
        s.stack.append(Frame(screen: .settings))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .about) ?? -1
        let effects = send(&s, .select, now: 1000)
        #expect(s.top.screen == .about)
        #expect(!effects.contains(where: Self.isRead))
        _ = s.aboutCounts  // a plain read of the state
        #expect(s.aboutCounts == AboutCounts(songs: nil, albums: nil, playlists: nil))
    }

    /// With the fake library behind the Store: the counts match the open list, and reading them
    /// asks the library for nothing.
    @MainActor @Test func theStoreCountsMatchTheListsWithTheFakeLibrary() async {
        let library = FakeLibrary()
        let store = Store(player: FakePlayer(), library: library, state: Self.phoneMenu(),
                          env: Dependencies(now: { 100 }, random: { _ in 0 }), platform: .phone)
        store.send(.wheel(1))
        store.send(.select)
        while store.state.top.loading { await Task.yield() }
        #expect(store.state.top.screen == .playlists)
        let fetches = library.fetches
        #expect(store.state.aboutCounts.playlists == store.state.rows(for: store.state.top).count)
        #expect(library.fetches == fetches)
    }
}

/// #1312, #1360 (Jason's OK 22:31 JST 12-25): the founder look shows on the iPhone About to
/// everyone who got the app before 31 December 2026 ends everywhere. About decides once, when it opens.
@Suite struct FounderEditionTests {
    static let cutoff = Founder.cutoff
    static let sandbox2013 = Date(timeIntervalSince1970: 1_375_340_400)  // Apple's sandbox date

    /// The phone's About, opened from Settings at `now`.
    static func openAbout(_ s: inout AppState, now: Double = 1000) {
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        s.top.sel = s.rows(for: s.top).firstIndex(of: .about) ?? -1
        _ = send(&s, .select, now: now)
    }

    /// Jason (15:35 JST 12-26): "End of 31 Dec, any time zone" = 2027-01-01 12:00:00 UTC, the end
    /// of 31 December at UTC-12.
    @Test func theCutOffIsTheEndOf31DecemberInEveryTimeZone() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        #expect(utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Self.cutoff)
                == DateComponents(year: 2027, month: 1, day: 1, hour: 12, minute: 0, second: 0))
        var west = Calendar(identifier: .gregorian)
        west.timeZone = TimeZone(secondsFromGMT: -12 * 3600)!
        #expect(west.dateComponents([.month, .day, .hour], from: Self.cutoff.addingTimeInterval(-1))
                == DateComponents(month: 12, day: 31, hour: 23))
    }

    @Test func beforeTheCutOffIsAFounderAtOrAfterIsNot() {
        #expect(Founder.decide(firstGot: Self.cutoff.addingTimeInterval(-1), sandbox: false) == true)
        #expect(Founder.decide(firstGot: Self.cutoff, sandbox: false) == false)
        #expect(Founder.decide(firstGot: Self.cutoff.addingTimeInterval(86_400), sandbox: false) == false)
    }

    @Test func notKnownIsNoAnswer() {
        #expect(Founder.decide(firstGot: nil, sandbox: false) == nil)
        #expect(Founder.decide(firstGot: nil, sandbox: true) == nil)
    }

    /// TestFlight and Xcode builds get the 2013 sandbox date: they show the line today; with the
    /// switch off, the sandbox date is not known.
    @Test func theSandboxDateFollowsItsSwitch() {
        #expect(Founder.decide(firstGot: Self.sandbox2013, sandbox: true) == Founder.sandboxShowsLine)
        #expect(Founder.decide(firstGot: Self.sandbox2013, sandbox: true, sandboxShowsLine: true) == true)
        #expect(Founder.decide(firstGot: Self.sandbox2013, sandbox: true, sandboxShowsLine: false) == nil)
    }

    @Test func theLogLineHasFixedWordsAndNoDate() {
        #expect(Founder.logLine(true) == "founder: yes")
        #expect(Founder.logLine(false) == "founder: no")
        #expect(Founder.logLine(nil) == "founder: not known")
    }

    /// The action: `founderNow` follows the answer; it changes nothing else on screen.
    @Test func appFirstGotSetsTheAnswerOnly() {
        var s = AboutCountsTests.phoneMenu()
        let before = s.stack
        _ = send(&s, .appFirstGot(Self.cutoff.addingTimeInterval(-60), sandbox: false))
        #expect(s.founderNow == true && s.stack == before)
        _ = send(&s, .appFirstGot(Self.cutoff.addingTimeInterval(60), sandbox: false))
        #expect(s.founderNow == false)
        _ = send(&s, .appFirstGot(nil, sandbox: false))
        #expect(s.founderNow == nil)
    }

    @Test func anEarlyBuyerSeesItWhenAboutOpens() {
        var s = AboutCountsTests.phoneMenu()
        _ = send(&s, .appFirstGot(Self.cutoff.addingTimeInterval(-60), sandbox: false))
        Self.openAbout(&s)
        #expect(s.top.screen == .about && s.aboutFounder && s.founderEdition)
    }

    @Test func aLaterBuyerAndAnErrorSeeTheStandardAbout() {
        for date in [Self.cutoff, nil] {
            var s = AboutCountsTests.phoneMenu()
            _ = send(&s, .appFirstGot(date, sandbox: false))
            Self.openAbout(&s)
            #expect(s.top.screen == .about && !s.founderEdition)
        }
    }

    /// No row moves: an answer that comes while About shows waits for the next open.
    @Test func anAnswerWhileAboutShowsWaitsForTheNextOpen() {
        var s = AboutCountsTests.phoneMenu()
        Self.openAbout(&s)
        #expect(!s.founderEdition)
        _ = send(&s, .appFirstGot(Self.cutoff.addingTimeInterval(-60), sandbox: false))
        #expect(s.top.screen == .about && !s.founderEdition)
        _ = send(&s, .menu)
        Self.openAbout(&s, now: 2000)
        #expect(s.founderEdition)
    }

    @Test func theMacNeverShowsIt() {
        for platform in [Platform.mac, .macStore] {
            var s = mainMenu()
            s.platform = platform
            #expect(!Features(platform).founderEdition)
            _ = send(&s, .appFirstGot(.distantPast, sandbox: false))
            Self.openAbout(&s)
            #expect(s.top.screen == .about && !s.founderEdition)
        }
        #expect(Features(.phone).founderEdition)
    }

    @Test func aTestCanStillForceIt() {
        AppState.$founderEditionOn.withValue(true) {
            #expect(AppState(platform: .phone).founderEdition)
        }
        #expect(!AppState(platform: .phone).founderEdition)
    }
}
