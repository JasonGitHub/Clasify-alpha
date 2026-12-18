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
        // A held cover that left memory: the place takes the next free one, and its old one is free.
        #expect(picks.tile(0, ready: ["b", "c", "d"]) == "d")
        #expect(picks.tile(3, ready: ["a", "b", "c", "d"]) == "a")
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
        #expect(FirstRunPicks.logLine(albums: 185, atPen: 40, atEnd: 103, readMs: 640)
            == "first run covers: 185 albums read, 40 loaded at the pen start, 103 at the end, read 640 ms")
        #expect(FirstRunPicks.logLine(albums: 0, atPen: 0, atEnd: 0, readMs: nil)
            == "first run covers: 0 albums read, 0 loaded at the pen start, 0 at the end, read -")
    }
}
