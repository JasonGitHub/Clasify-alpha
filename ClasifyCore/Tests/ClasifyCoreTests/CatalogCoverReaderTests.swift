import Testing
@testable import ClasifyCore

/// #1425: a library of 10,000 songs asked Apple's catalog for every cover, 100 songs per request,
/// at each start and each reread. A fake catalog counts the requests; nothing touches the network.
@MainActor
struct CatalogCoverReaderTests {
    @MainActor final class FakeCatalog {
        var songs: [CatalogSong]
        var requests = 0
        var asked: [[CatalogKey]] = []
        var works = true
        init(_ songs: [CatalogSong]) { self.songs = songs }

        func ask(_ keys: [CatalogKey]) -> CatalogAnswer {
            requests += (keys.count + 99) / 100
            asked.append(keys)
            guard works else { return CatalogAnswer(songs: [], complete: false) }
            let wanted = Set(keys)
            return CatalogAnswer(songs: songs.filter {
                wanted.contains(.id($0.id)) || $0.isrc.map { wanted.contains(.isrc($0)) } == true
            }, complete: true)
        }
    }

    static func cover(_ picture: String) -> CatalogCover {
        let base = "https://is1-ssl.mzstatic.com/image/thumb/\(picture)/"
        return CatalogCover(small: base + "300x300bb.jpg", large: base + "640x640bb.jpg")
    }

    /// `count` library songs with a catalog ID each, 10 songs per album picture.
    static func library(_ count: Int) -> (songs: [CatalogCoverReader.Song], catalog: FakeCatalog) {
        ((0..<count).map { .init(id: "i.\($0)", album: "Album \($0 / 10)", key: .id("\($0)")) },
         FakeCatalog((0..<count).map {
             CatalogSong(id: "\($0)", isrc: "R\($0)", album: "Album \($0 / 10)", cover: cover("p\($0 / 10)"))
         }))
    }

    static let day = 24.0 * 60 * 60

    func read(_ reader: CatalogCoverReader, _ songs: [CatalogCoverReader.Song], _ catalog: FakeCatalog, now: Double = 0,
              saved: [String: CatalogCover] = [:]) async -> CatalogCoverReader.Covers {
        await reader.covers(for: songs, saved: { saved[$0] }, now: now) { catalog.ask($0) }
    }

    func recheck(_ reader: CatalogCoverReader, _ catalog: FakeCatalog, now: Double = 0) async -> Int {
        await reader.recheck(now: { now }, busy: { false }, sleep: { _ in }) { catalog.ask($0) }
    }

    @Test func aRereadAsksForNoCoverItKnowsAndGivesTheSameCovers() async {
        let (songs, catalog) = Self.library(1_000), reader = CatalogCoverReader()
        let first = await read(reader, songs, catalog)
        #expect(catalog.requests == 10)
        #expect(first.covers.count == 1_000)
        let again = await read(reader, songs, catalog, now: 1)
        #expect(catalog.requests == 10)  // before: 20
        #expect(again == first)
    }

    @Test func aNewSongIsTheOnlyOneAsked() async {
        let (songs, catalog) = Self.library(300), reader = CatalogCoverReader()
        _ = await read(reader, Array(songs.dropLast()), catalog)
        let all = await read(reader, songs, catalog, now: 1)
        #expect(catalog.asked.last == [.id("299")])
        #expect(all.covers["i.299"] == Self.cover("p29"))
    }

    /// The Songs setting All: a playlist's library songs were covered by the library read, and a
    /// playlist can name the same catalog song with another ID.
    @Test func aPlaylistAsksOnlyForSongsTheLibraryReadDidNotCover() async {
        let (songs, catalog) = Self.library(200), reader = CatalogCoverReader()
        _ = await read(reader, Array(songs.prefix(150)), catalog)
        let playlist = [songs[0], .init(id: "p.1", album: "Album 0", key: .id("1")), songs[199]]
        let got = await read(reader, playlist, catalog, now: 1)
        #expect(catalog.asked.last == [.id("199")])
        #expect(got.covers == ["i.0": Self.cover("p0"), "p.1": Self.cover("p0"), "i.199": Self.cover("p19")])
    }

    @Test func aStartWithSavedCoversAsksAfterTheListNotBefore() async {
        let (songs, catalog) = Self.library(1_000)
        let live = await read(CatalogCoverReader(), songs, catalog)
        catalog.requests = 0
        let reader = CatalogCoverReader()
        let start = await read(reader, songs, catalog, saved: live.covers)
        #expect(catalog.requests == 0)
        #expect(start == live)
        #expect(await recheck(reader, catalog) == 0)  // nothing changed
        #expect(catalog.requests == 10)
        #expect(await read(reader, songs, catalog, now: 1) == live)
        #expect(await recheck(reader, catalog, now: 1) == 0)
        #expect(catalog.requests == 10)
    }

    @Test func aChangedCoverComesWithTheQuietCheck() async {
        let (songs, catalog) = Self.library(20)
        let old = await read(CatalogCoverReader(), songs, catalog).covers
        catalog.songs[3] = CatalogSong(id: "3", isrc: "R3", album: "Album 0", cover: Self.cover("new"))
        let reader = CatalogCoverReader()
        #expect(await read(reader, songs, catalog, saved: old).covers["i.3"] == Self.cover("p0"))
        #expect(await recheck(reader, catalog) == 1)
        let next = await read(reader, songs, catalog, now: 1, saved: old)
        #expect(next.covers["i.3"] == Self.cover("new"))
        #expect(next.covers["i.4"] == Self.cover("p0"))
    }

    @Test func theSamePictureOnAnotherServerIsNoChange() async {
        let (songs, catalog) = Self.library(1), reader = CatalogCoverReader()
        let first = await read(reader, songs, catalog)
        let moved = "https://is5-ssl.mzstatic.com/image/thumb/p0/"
        catalog.songs[0] = CatalogSong(id: "0", isrc: "R0", album: "Album 0",
                                       cover: CatalogCover(small: moved + "300x300bb.jpg", large: moved + "640x640bb.jpg"))
        _ = await read(reader, songs, catalog, now: Self.day)
        #expect(await recheck(reader, catalog, now: Self.day) == 0)
        #expect(catalog.requests == 2)
        #expect(await read(reader, songs, catalog, now: Self.day) == first)
    }

    @Test func aKnownCoverIsCheckedOnceADayAndASongWithNoneAfter10Minutes() async {
        let (songs, catalog) = Self.library(2), reader = CatalogCoverReader()
        catalog.songs[1] = CatalogSong(id: "1", isrc: "R1", album: "Album 0", cover: nil)
        func checked(at now: Double) async -> [CatalogKey] {
            catalog.asked = []
            _ = await read(reader, songs, catalog, now: now)
            #expect(catalog.asked.isEmpty)
            _ = await recheck(reader, catalog, now: now)
            return catalog.asked.flatMap { $0 }
        }
        _ = await read(reader, songs, catalog)
        #expect(await checked(at: 599) == [])
        #expect(await checked(at: 600) == [.id("1")])
        #expect(await checked(at: Self.day) == [.id("0"), .id("1")])
    }

    /// The saved file does not say whether a cover came from the song's own release, and the album
    /// key needs that (`OutsideAlbumKeys`), so a song with no catalog ID asks first in each run.
    @Test func aSongWithNoCatalogIDAsksOnceARunAndKeepsItsRelease() async {
        let catalog = FakeCatalog([
            CatalogSong(id: "9", isrc: "R", album: "Best Of", cover: Self.cover("best")),
            CatalogSong(id: "7", isrc: "R", album: "ALBUM", cover: Self.cover("album")),
        ])
        let mine = CatalogCoverReader.Song(id: "i.1", album: "Album", key: .isrc("R"))
        let other = CatalogCoverReader.Song(id: "i.2", album: "Live", key: .isrc("R"))
        let reader = CatalogCoverReader(), saved = ["i.1": Self.cover("best"), "i.2": Self.cover("best")]
        let first = await read(reader, [mine, other], catalog, saved: saved)
        #expect(catalog.requests == 1)
        #expect(first.covers == ["i.1": Self.cover("album"), "i.2": Self.cover("best")])
        #expect(first.catalogIDs == ["i.1": "7"])
        #expect(await read(reader, [mine, other], catalog, now: 1) == first)
        // Its catalog ID is known now, so the next read has that key (`AppleMusicReads.catalogID`).
        let byID = await read(reader, [.init(id: "i.1", album: "Album", key: .id("7"))], catalog, now: 1)
        #expect(byID.covers == ["i.1": Self.cover("album")])
        #expect(catalog.requests == 1)
    }

    @Test func aFailedReadLeavesItsSongsUnknownAndTheNextReadAsksThemAgain() async {
        let (songs, catalog) = Self.library(3), reader = CatalogCoverReader()
        _ = await read(reader, [songs[0]], catalog)
        catalog.works = false
        let failed = await read(reader, songs, catalog, now: 1)
        #expect(failed.covers == ["i.0": Self.cover("p0")])  // known, so no longer lost
        #expect(failed.unknown == ["i.1", "i.2"])
        catalog.works = true
        let next = await read(reader, songs, catalog, now: 2)
        #expect(catalog.asked.last == [.id("1"), .id("2")])
        #expect(next.covers.count == 3 && next.unknown.isEmpty)
    }

    @Test func aQuietCheckThatFailsStopsLosesNothingAndGoesOnAfterTheNextRead() async {
        let (songs, catalog) = Self.library(250), reader = CatalogCoverReader()
        let first = await read(reader, songs, catalog)
        #expect(await read(reader, songs, catalog, now: Self.day) == first)
        (catalog.works, catalog.requests) = (false, 0)
        #expect(await recheck(reader, catalog, now: Self.day) == 0)
        #expect(catalog.requests == 1)
        #expect(await read(reader, songs, catalog, now: Self.day) == first)
        (catalog.works, catalog.requests) = (true, 0)
        #expect(await recheck(reader, catalog, now: Self.day) == 0)
        #expect(catalog.requests == 3)
    }

    @Test func theQuietCheckWaitsForOtherReadsAndAsks100AtATime() async {
        let (songs, catalog) = Self.library(250), reader = CatalogCoverReader()
        _ = await read(reader, songs, catalog)
        _ = await read(reader, songs, catalog, now: Self.day)
        catalog.asked = []
        var waits = 0
        _ = await reader.recheck(now: { Self.day }, busy: { waits < 2 }, sleep: { _ in
            #expect(catalog.asked.isEmpty)
            waits += 1
        }) { catalog.ask($0) }
        #expect(waits == 2)
        #expect(catalog.asked.map(\.count) == [100, 100, 50])
    }

    @Test func aLogOutForgetsAndDropsTheAnswerThatWasOnItsWay() async {
        let (songs, catalog) = Self.library(1), reader = CatalogCoverReader()
        _ = await reader.covers(for: songs, saved: { _ in nil }, now: 0) { keys in
            reader.forget()  // the log out comes while Apple answers
            return catalog.ask(keys)
        }
        _ = await read(reader, songs, catalog)
        #expect(catalog.requests == 2)
        reader.forget()
        _ = await read(reader, songs, catalog)
        #expect(catalog.requests == 3)
    }
}
