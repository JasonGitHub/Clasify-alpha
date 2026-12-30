import Testing
@testable import ClasifyCore

/// CLA-438: Play soon after a start waits for the last run's song, so its search must not wait for
/// covers or the network when a playlist on the phone has it.
@MainActor @Suite struct ResumeSearchTests {
    /// The start's reads, with a count of each. The playlist songs are the shared reads, as in the
    /// app. A read that is `held` answers only after `open()`.
    @MainActor final class Phone {
        struct Down: Error {}
        var library: String?, catalog: String?
        var libraryFails = false, catalogFails = false, catalogHeld = false
        var lists: [(id: String, songs: [String])] = []
        var heldLists: Set<String> = [], coverNotKnown: Set<String> = []
        private(set) var catalogAsks = 0, songReads: [String] = [], mostAtOnce = 0
        private var atOnce = 0
        private let songs = SharedReads<String, [String]>()
        private var waiting: [CheckedContinuation<Void, Never>] = [], isOpen = false

        func open() { isOpen = true; waiting.forEach { $0.resume() }; waiting = [] }
        func hold() async { if !isOpen { await withCheckedContinuation { waiting.append($0) } } }

        func read(_ id: String) async -> [String] {
            (try? await songs.value(id) {
                self.songReads.append(id)
                self.atOnce += 1
                self.mostAtOnce = max(self.mostAtOnce, self.atOnce)
                await Task.yield()
                if self.heldLists.contains(id) { await self.hold() }
                self.atOnce -= 1
                return self.lists.first { $0.id == id }?.songs ?? []
            }) ?? []
        }

        func search(_ song: String) -> ResumeSearch<String> {
            ResumeSearch(
                library: { if self.libraryFails { throw Down() }; return self.library },
                catalog: {
                    self.catalogAsks += 1
                    if self.catalogHeld { await self.hold() }
                    if self.catalogFails { throw Down() }
                    return self.catalog
                },
                playlists: { self.lists.map(\.id) },
                inPlaylist: { await self.read($0).first { $0 == song && !self.coverNotKnown.contains($0) } },
                kept: {
                    for songs in await self.songs.values() where songs.contains(song) { return song }
                    return nil
                })
        }

        /// What `resumeSong` does for the setting All: the search, then the whole list, whose
        /// playlist list waits for its covers (`readPlaylists`, 2 s at most; here until `open()`).
        func resume(_ song: String) async -> String {
            switch await search(song).find() {
            case .byID: return "by ID"
            case .inPlaylist: return "in a playlist"
            case .none(let failed):
                await hold()
                for list in lists where await read(list.id).contains(song) { return "in its whole list" }
                return failed ? "failed" : "gone"
            }
        }

        /// The answer when it comes with no `open()`, else nil: the search still waits.
        func soon(_ song: String) async -> String? {
            var answer: String?
            let task = Task { answer = await self.resume(song) }
            for _ in 0..<2_000 where answer == nil { await Task.yield() }
            let early = answer
            open()
            await task.value
            return early
        }
    }

    /// Build 211: Play waited 1.5 s for a song that only a playlist has. Red on main's order.
    @Test func aPlaylistSongDoesNotWaitForThePlaylistCovers() async {
        let phone = Phone()
        phone.lists = [("a", ["1", "2"]), ("b", ["3"])]
        #expect(await phone.soon("3") == "in a playlist")
    }

    /// The catalog ask by ID is on the network, the playlist's songs are on the phone.
    @Test func aPlaylistSongDoesNotWaitForTheCatalog() async {
        let phone = Phone()
        phone.lists = [("a", ["1"]), ("b", ["3"])]
        phone.catalogHeld = true
        #expect(await phone.soon("3") == "in a playlist")
    }

    /// A playlist read that hangs does not hold the song from the catalog.
    @Test func aCatalogSongDoesNotWaitForThePlaylists() async {
        let phone = Phone()
        phone.lists = [("a", ["1"])]
        phone.heldLists = ["a"]
        phone.catalog = "9"
        #expect(await phone.soon("9") == "by ID")
    }

    /// As before: a song in the phone's library asks nothing else.
    @Test func aLibrarySongReadsNothingMore() async {
        let phone = Phone()
        phone.lists = [("a", ["1"])]
        phone.library = "1"
        #expect(await phone.soon("1") == "by ID")
        #expect(phone.catalogAsks == 0 && phone.songReads.isEmpty)
    }

    /// The reads at a start with 14 playlists, as on build 211: the merged Songs list reads each
    /// playlist anyway. The search makes some of those reads sooner, and none twice.
    @Test func theSearchAddsNoRead() async {
        let phone = Phone()
        phone.lists = (0..<14).map { ("p\($0)", ["s\($0)"]) }
        let search = phone.search("s5")
        guard case .inPlaylist("s5") = await search.find() else { Issue.record("not found"); return }
        #expect(phone.mostAtOnce == 4)
        #expect(search.asked < 14)  // it stops at the song
        for list in phone.lists { _ = await phone.read(list.id) }  // the merged Songs list
        #expect(phone.songReads.count == 14 && Set(phone.songReads).count == 14)
        #expect(phone.catalogAsks == 1)
    }

    /// As before: a song that nothing knows is "gone" only when no read by ID failed.
    @Test(arguments: [(false, false, "gone"), (true, false, "failed"), (false, true, "failed")])
    func aSongNotFound(libraryFails: Bool, catalogFails: Bool, answer: String) async {
        let phone = Phone()
        phone.lists = [("a", ["1"])]
        (phone.libraryFails, phone.catalogFails) = (libraryFails, catalogFails)
        phone.open()
        #expect(await phone.resume("7") == answer)
    }

    /// With no playlist to look in (an album, an artist), a kept playlist read still gives it.
    @Test func aKeptReadGivesTheSong() async {
        let phone = Phone()
        phone.lists = [("a", ["1"])]
        _ = await phone.read("a")
        phone.lists = []
        #expect(await phone.soon("1") == "in a playlist")
    }

    /// A song whose cover is not known goes the way it went before: the catalog, then the whole list.
    /// So it never shows sooner with an empty cover.
    @Test func aSongWithNoKnownCoverGoesTheOldWay() async {
        let phone = Phone()
        phone.lists = [("a", ["1"])]
        phone.coverNotKnown = ["1"]
        #expect(await phone.soon("1") == nil)
        #expect(await phone.resume("1") == "in its whole list")
        let known = Phone()
        known.lists = phone.lists
        known.coverNotKnown = ["1"]
        known.catalog = "1"
        #expect(await known.soon("1") == "by ID")
    }

    /// "Known" = the cover reader gives that cover with no ask: from the last runs, or from this one.
    /// Not one that is only a picture on the phone, and not a song with no catalog ID.
    @Test func aKnownCoverNeedsNoAsk() async {
        let (songs, catalog) = CatalogCoverReaderTests.library(2), reader = CatalogCoverReader()
        let song = songs[0], cover = CatalogCoverReaderTests.cover("saved")
        #expect(!reader.knows(song, saved: { _ in nil }))
        #expect(!reader.knows(.init(id: "i.0", album: nil, key: .isrc("R0")), saved: { _ in cover }))
        #expect(!reader.knows(song, saved: { _ in LibraryCover.covers(persistentID: 1) }))
        #expect(reader.knows(song, saved: { _ in cover }))
        let read = await reader.covers(for: [song], saved: { _ in cover }, now: 0) { catalog.ask($0) }
        #expect(read.covers == ["i.0": cover] && catalog.requests == 0)
        _ = await reader.covers(for: [songs[1]], saved: { _ in nil }, now: 0) { catalog.ask($0) }
        #expect(reader.knows(songs[1], saved: { _ in nil }))
    }

    /// The song on Now Playing after an early Play, found before any list: its cover is there from its
    /// first moment, and it stays the same while the lists land, also with their covers still to come.
    @Test func theSongsCoverIsThereFromItsFirstMoment() {
        let song = LaunchCoversTests.song, all = Playlist.allSongsID
        var s = AppState(platform: .phone)
        s.setupDone = true; s.service = .appleMusic; s.words = .appleMusic
        s.resumeWaiting = ResumeSpot(service: .appleMusic, list: all, track: song.id, t: 5)
        send(&s, .launch, now: 1000)
        send(&s, .restored(token: s.authAttempt, ok: true), now: 1000)
        send(&s, .play, now: 1000.3)
        #expect(s.current == nil)
        send(&s, .resumeRead(list: all, track: song.id, tracks: [song]), now: 1000.5)
        func check(_ step: String) {
            #expect(s.top.screen == .now && s.current == TrackRef(playlist: all, track: song.id), "\(step)")
            let shown = s.current.flatMap { s.track($0) }
            #expect(shown?.coverID == song.coverID && shown?.largeCoverID == song.largeCoverID, "\(step)")
            #expect(s.mainArt.isEmpty || s.mainArt.first?.coverID != nil, "\(step)")
        }
        check("found")
        let bare = Track(id: song.id, title: song.title, artist: song.artist, duration: 200, album: song.album, coverUnknown: true)
        for list in [Playlist.libraryID, all] {
            guard let token = s.artReads[list] else { continue }
            send(&s, .artTracksRead(token: token, playlist: list, tracks: list == all ? LaunchCoversTests.own + [bare] : LaunchCoversTests.own), now: 1001)
            check("read \(list)")
        }
        #expect(s.loadedTracks.contains(all))
    }
}
