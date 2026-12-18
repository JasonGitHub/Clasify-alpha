import Testing

@testable import ClasifyCore

/// First run v2 (Jason, 12-18: "absolutely no duplicate"): each album shows at most once on the
/// whole screen, at the four library sizes of the spec's MATCH list.
@Suite struct FirstRunPicksTests {
    static let places = FirstRunFlow.tilePlaces, riders = FirstRunFlow.riders

    /// Every tile place and every rider asks, in a mixed order (tiles show along the word while
    /// riders come in on the silk), with all of `albums` loaded.
    static func screen(_ albums: Int, ready loaded: Set<Int>? = nil) -> (tiles: [String?], riders: [String?]) {
        let covers = (0..<min(albums, FirstRunFlow.coverLimit)).map { "album-\($0)" }
        let ready = covers.enumerated().filter { loaded?.contains($0.offset) ?? true }.map(\.element)
        let on = FirstRunPicks.onPlaces(albums: covers.count, places: places)
        let tileCount = on.filter { $0 }.count
        var picks = FirstRunPicks()
        var tiles = [String?](repeating: nil, count: places), riders = [String?](repeating: nil, count: Self.riders)
        for step in 0..<max(places, Self.riders) {
            if step < Self.riders { riders[step] = picks.rider(step, ready: ready, covers: covers, tiles: tileCount) }
            if step < places, on[step] { tiles[step] = picks.tile(step, ready: ready) }
        }
        return (tiles, riders)
    }

    @Test(arguments: [15, 60, 185, 400])
    func noAlbumShowsTwice(albums: Int) {
        let (tiles, riders) = Self.screen(albums)
        let shown = (tiles + riders).compactMap { $0 }
        #expect(Set(shown).count == shown.count, "a repeat with \(albums) albums")
        let tileCount = min(albums, Self.places)
        #expect(tiles.compactMap { $0 }.count == tileCount)
        #expect(riders.compactMap { $0 }.count == min(Self.riders, max(0, albums - Self.places)))
        // The riders show only albums no tile shows.
        #expect(Set(riders.compactMap { $0 }).isDisjoint(with: Set(tiles.compactMap { $0 })))
    }

    @Test func theTilePlacesSpreadEvenlyAlongTheWord() {
        #expect(FirstRunPicks.onPlaces(albums: 0, places: 77).allSatisfy { !$0 })
        let one = FirstRunPicks.onPlaces(albums: 1, places: 77)
        #expect(one.filter { $0 }.count == 1 && one[0])
        for albums in [2, 15, 60, 76, 77, 185] {
            let on = FirstRunPicks.onPlaces(albums: albums, places: 77)
            let idx = on.indices.filter { on[$0] }
            #expect(idx.count == min(albums, 77) && idx.first == 0 && idx.last == 76)
            // Even: the gaps differ by at most one place.
            let gaps = zip(idx, idx.dropFirst()).map { $1 - $0 }
            #expect((gaps.max() ?? 0) - (gaps.min() ?? 0) <= 1)
        }
    }

    @Test func aTileTakesTheNextLoadedUnusedCoverAndKeepsIt() {
        var picks = FirstRunPicks()
        #expect(picks.tile(0, ready: []) == nil)  // nothing loaded: the place stays empty
        #expect(picks.tile(0, ready: ["a", "b"]) == "a")
        #expect(picks.tile(1, ready: ["a", "b"]) == "b")
        #expect(picks.tile(2, ready: ["a", "b"]) == nil)  // all used: empty, never a repeat
        #expect(picks.tile(0, ready: ["c", "a", "b"]) == "a")  // no swap in flight
        #expect(picks.tile(2, ready: ["c", "a", "b"]) == "c")  // a cover that came later
        // A held cover that left memory: the place takes the next one never shown. Its old one
        // never goes to another place, also when it comes back (zero repeats over the run).
        #expect(picks.tile(0, ready: ["b", "c", "d"]) == "d")
        #expect(picks.tile(3, ready: ["a", "b", "c", "d"]) == nil)
        #expect(picks.tile(3, ready: ["a", "b", "c", "d", "e"]) == "e")
    }

    /// The tile places are fixed the first time they are asked with albums: later albums (the
    /// song covers after the small read, or a late small read) never add or remove a place the
    /// pen may have passed; they go to the riders.
    @Test func thePlacesAreFixedOnceSet() {
        var picks = FirstRunPicks()
        #expect(picks.places(albums: 0, places: 77).allSatisfy { !$0 })  // nothing yet: not fixed
        let first = picks.places(albums: 12, places: 77)
        #expect(first.filter { $0 }.count == 12)
        #expect(picks.places(albums: 103, places: 77) == first)
        #expect(picks.places(albums: 5, places: 77) == first)
    }

    /// A run over time, frame by frame, for each library size: covers come late (a third at the
    /// start, the rest later), the album count grows (songs, then the small read), one held cover
    /// leaves memory and comes back. Over the whole run each album is on at most one place or
    /// rider, a place never changes on/off, and a tile never changes its album while it holds one.
    @Test(arguments: [15, 60, 185, 400])
    func noAlbumOnTwoPlacesOverTheWholeRun(albums: Int) {
        let all = (0..<min(albums, FirstRunFlow.coverLimit)).map { "album-\($0)" }
        var picks = FirstRunPicks(), owner: [String: Int] = [:], on: [Bool]?
        var dropped: String?
        for frame in 0..<60 {
            // The songs' albums first (a quarter), then the small read's full list from frame 10.
            let covers = frame < 10 ? Array(all.prefix(max(1, all.count / 4))) : all
            // A third loaded at the start, all by frame 30.
            var ready = covers.enumerated().filter { frame >= 30 || $0.offset % 3 == 0 }.map(\.element)
            if frame == 20 { dropped = picks.picks[2] ?? picks.picks[0] }  // a held cover leaves memory...
            if frame >= 20 && frame < 40, let dropped { ready.removeAll { $0 == dropped } }  // ...and comes back at 40
            let now = picks.places(albums: covers.count, places: Self.places)
            if let on { #expect(now == on, "the places changed at frame \(frame)") } else if covers.count > 0 { on = now }
            let tiles = now.filter { $0 }.count
            for i in 0..<max(Self.places, Self.riders) {
                let shown = min(Self.places + Self.riders, frame * 4)  // places and riders show over time
                if i < Self.riders, Self.places + i < shown, let c = picks.rider(i, ready: ready, covers: covers, tiles: tiles) {
                    #expect(owner[c, default: FirstRunPicks.riderKey + i] == FirstRunPicks.riderKey + i, "\(c) on two places")
                    owner[c] = FirstRunPicks.riderKey + i
                }
                if i < Self.places, now[i], i < shown, let c = picks.tile(i, ready: ready) {
                    #expect(owner[c, default: i] == i, "\(c) on two places")
                    owner[c] = i
                }
            }
        }
        // At the end all is loaded: the fixed places and the riders show every album they can,
        // less at most the one the dropped cover's place gave up (it keeps its new album).
        let tiles = (on ?? []).filter { $0 }.count, held = Set(picks.picks.values).count
        #expect(picks.picks.count == held)
        #expect(held >= min(all.count, tiles + Self.riders) - 1 && held <= min(all.count, tiles + Self.riders))
    }

    @Test func notAllLoadedStillNoRepeat() {
        let (tiles, riders) = Self.screen(185, ready: Set(stride(from: 0, to: 103, by: 3)))
        let shown = (tiles + riders).compactMap { $0 }
        #expect(Set(shown).count == shown.count && !shown.isEmpty)
    }

    @Test func ridersUseOnlyAlbumsPastTheTiles() {
        var picks = FirstRunPicks()
        let covers = ["t0", "t1", "r0", "r1"]
        #expect(picks.rider(0, ready: covers, covers: covers, tiles: 2) == "r0")
        #expect(picks.rider(1, ready: ["t0", "t1", "r1"], covers: covers, tiles: 2) == "r1")
        #expect(picks.rider(2, ready: covers, covers: covers, tiles: 2) == nil)  // none left: no rider
        #expect(picks.tile(0, ready: covers) == "t0")
    }

    @Test func theSameAlbumNameAndArtistIsOneAlbum() {
        let a = FirstRunAlbum(cover: "lib-1", name: "Blue Train", artist: "John Coltrane")
        let b = FirstRunAlbum(cover: "song-9", name: " blue train", artist: "JOHN COLTRANE ")
        let c = FirstRunAlbum(cover: "lib-2", name: "Blue Train", artist: "Someone Else")
        #expect(a.key == b.key && a.key != c.key)
        #expect(FirstRunAlbum(cover: "x").key != FirstRunAlbum(cover: "y").key)
        let song = Track(id: "t", title: "Moment's Notice", artist: "John Coltrane", duration: 1, coverID: "song-9",
                         album: Album(id: "al", name: "Blue Train"))
        #expect(FirstRunAlbum(song)?.key == a.key)
    }

    @Test func theReadAsksForEveryPlaceAndRider() {
        #expect(FirstRunFlow.tilePlaces == 77 && FirstRunFlow.riders == 26)
        #expect(FirstRunFlow.coverLimit == 103)
    }

    @Test func theLogLineHasCountsAndTimesOnly() {
        #expect(FirstRunPicks.logLine(albums: 185, knownMs: 640, atPen: 40, atPenOf: 103, atEnd: 103)
            == "first run covers: 185 albums read, known at 640 ms, loaded at the pen start 40 of 103, 103 at the end")
        #expect(FirstRunPicks.logLine(albums: 0, knownMs: nil, atPen: 0, atPenOf: 0, atEnd: 0)
            == "first run covers: 0 albums read, known at -, loaded at the pen start 0 of 0, 0 at the end")
    }

    /// Codex P2 on #1038: the first read keys a library song by its LIBRARY album (album artist),
    /// so a compilation with songs by several artists is one album. The small read gives each
    /// song the album artist of the album of that title in its album read, so it keys the same
    /// and takes one song of the compilation. A title with no album read keeps the song artist.
    @Test func aCompilationIsOneAlbumWithTheFirstReadsKey() {
        let albums: [(name: String, artist: String)] = [("Now 100", "Various Artists"), ("Blue", "Joni Mitchell"),
                                                        ("Greatest Hits", "Queen"), ("Greatest Hits", "ABBA")]
        let songs: [(album: String?, artist: String)] = [
            ("Now 100", "Artist A"), ("now 100 ", "Artist B"), ("Blue", "Joni Mitchell"),
            ("Greatest Hits", "ABBA"), ("Greatest Hits", "Someone"), ("Not Read", "X"), (nil, "Y"),
        ]
        let keyed = FirstRunAlbum.withLibraryArtists(songs, albums: albums)
        #expect(keyed.map { $0.artist } == ["Various Artists", "Various Artists", "Joni Mitchell", "ABBA", "Someone", "X", "Y"])
        #expect(FirstRunAlbum.onePerAlbum(keyed, limit: 103) == [0, 2, 3, 4, 5])
        let track = Track(id: "t", title: "Song", artist: "Artist B", duration: 1, coverID: "c",
                          album: Album(id: "al", name: "Now 100", artist: "Various Artists"))
        #expect(FirstRunAlbum(cover: "c", name: keyed[1].album, artist: keyed[1].artist).key == FirstRunAlbum(track)?.key)
    }

    /// CTO on #1038 (3d3e383): the tile places count only library albums that can get a cover
    /// (MusicKit gives them an artwork), so no place waits for an album with no art. A count read
    /// that reached its limit may have more albums past it: then the limit counts, as on main
    /// where the first read sees them all.
    @Test func theAlbumCountForThePlacesLeavesOutAlbumsWithNoArt() {
        let sixty = (0..<60).map { $0 % 3 != 0 }  // 20 of 60 with no artwork
        #expect(FirstRunAlbum.placeCount(hasArt: sixty, limit: 103) == 40)
        #expect(FirstRunAlbum.placeCount(hasArt: Array(repeating: true, count: 29), limit: 103) == 29)
        #expect(FirstRunAlbum.placeCount(hasArt: (0..<103).map { $0 % 2 == 0 }, limit: 103) == 103)  // more may follow
        #expect(FirstRunAlbum.placeCount(hasArt: [], limit: 103) == 0)
        var picks = FirstRunPicks()
        #expect(picks.places(albums: FirstRunAlbum.placeCount(hasArt: sixty, limit: 103), places: 77).filter { $0 }.count == 40)
    }

    /// Plan C (CTO OK 19:18 JST 12-18): the small read takes one song per album, in order, with
    /// the key the first read gives the same song's album (album name + song artist). Songs with
    /// no album name are left to the first read.
    @Test func theSmallSongReadTakesOneSongPerAlbumWithTheFirstReadsKey() {
        let songs: [(album: String?, artist: String)] = [
            ("Blue Train", "John Coltrane"), (" blue train", "JOHN COLTRANE "), (nil, "x"), ("", "x"),
            ("Kind of Blue", "Miles Davis"), ("Blue Train", "Lee Morgan"), ("Giant Steps", "John Coltrane"),
        ]
        #expect(FirstRunAlbum.onePerAlbum(songs, limit: 103) == [0, 4, 5, 6])
        #expect(FirstRunAlbum.onePerAlbum(songs, limit: 2) == [0, 4])
        #expect(FirstRunAlbum.onePerAlbum([], limit: 2).isEmpty)
        let track = Track(id: "t", title: "Moment's Notice", artist: "John Coltrane", duration: 1, coverID: "c",
                          album: Album(id: "al", name: "Blue Train", artist: "John Coltrane"))
        #expect(FirstRunAlbum(cover: "c", name: songs[1].album, artist: songs[1].artist).key == FirstRunAlbum(track)?.key)
    }
}

/// 12-18 (log only): each tile place counts once, as ridden in (drawn at its entry, within two
/// frames) or popped in late (its cover loaded after its entry).
@Test func eachTilePlaceCountsOnceAsRiddenInOrPoppedLate() {
    var picks = FirstRunPicks()
    picks.drawn(0, at: 1.0, entry: 1.0)
    picks.drawn(1, at: 1.03, entry: 1.0)  // within two frames
    picks.drawn(2, at: 2.4, entry: 1.0)  // its cover came late
    picks.drawn(2, at: 2.5, entry: 1.0)
    picks.drawn(0, at: 3.0, entry: 1.0)  // drawn again: counted once
    #expect(picks.rodeIn == 2 && picks.poppedLate == 1)
    #expect(FirstRunPicks.tilesLine(places: 77, on: 29, rodeIn: 3, popped: 26, firstMs: 1290, allMs: 2410, allFailed: false)
        == "first run tiles: 77 places, 29 on, 3 rode in, 26 popped late; reads: first 1290 ms, all 2410 ms")
    #expect(FirstRunPicks.tilesLine(places: 77, on: 0, rodeIn: 0, popped: 0, firstMs: nil, allMs: nil, allFailed: false)
        == "first run tiles: 77 places, 0 on, 0 rode in, 0 popped late; reads: first -, all -")
    #expect(FirstRunPicks.tilesLine(places: 77, on: 5, rodeIn: 5, popped: 0, firstMs: 900, allMs: 1500, allFailed: true)
        .hasSuffix("all failed"))
}
