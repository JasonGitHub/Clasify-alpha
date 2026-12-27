import Testing
@testable import ClasifyCore

/// #1453: on the iPhone, a library song with no cover from Apple's image server shows the picture
/// stored with the song. Made-up IDs and a fake library; no picture and no network.
@MainActor @Suite struct OwnCoversTests {
    typealias Reader = CatalogCoverReader
    typealias Old = RememberedCoverIDTests
    static func own(_ pid: UInt64) -> CatalogCover {
        CatalogCover(small: "itlib:\(String(pid, radix: 16)):300", large: "itlib:\(String(pid, radix: 16)):640")
    }

    /// The pictures stored on the phone, by song ID. `held`: it answers only after `open()`.
    @MainActor final class Phone {
        var pictures: [String: UInt64], asked: [[String]] = []
        private var held: Bool, waiting: [CheckedContinuation<Void, Never>] = []
        init(_ pictures: [String: UInt64], held: Bool = false) { self.pictures = pictures; self.held = held }
        func open() { held = false; waiting.forEach { $0.resume() }; waiting = [] }
        func own(_ songs: [String]) -> OwnCovers {
            OwnCovers(songs: songs.map { .init(id: $0, key: $0) }) { songs in
                self.asked.append(songs.map(\.id))
                if self.held { await withCheckedContinuation { self.waiting.append($0) } }
                return self.pictures.filter { p in songs.contains { $0.id == p.key } }
            }
        }
    }

    /// "s": Apple has its cover. "n": Apple knows the song, with no cover. "f": a file with no key.
    static let asks: [Reader.Song] = [.init(id: "s", album: "A", key: .id("1")), .init(id: "n", album: "B", key: .isrc("R2"))]
    static let server = CatalogCoverReaderTests.cover("p1")
    static func catalog() -> CatalogCoverReaderTests.FakeCatalog {
        .init([CatalogSong(id: "1", isrc: "R1", album: "A", cover: server), CatalogSong(id: "2", isrc: "R2", album: "B", cover: nil)])
    }
    static let ids = ["s", "n", "f"]

    func read(_ phone: Phone, _ catalog: CatalogCoverReaderTests.FakeCatalog, saved: [String: CatalogCover] = [:]) async -> Reader.Covers {
        await Reader().covers(for: Self.asks, saved: { saved[$0] }, now: 0, own: phone.own(Self.ids)) { catalog.ask($0) }
    }

    // MARK: - The read

    /// Red on main: such a song had no cover on any screen.
    @Test func aSongWithNoServerCoverGetsItsOwnPictureAndAServerCoverWins() async {
        let phone = Phone(["s": 1, "n": 2, "f": 3])
        let got = await read(phone, Self.catalog())
        #expect(got.covers == ["s": Self.server, "n": Self.own(2), "f": Self.own(3)] && got.unknown.isEmpty)
        #expect(phone.asked.map { $0.sorted() } == [["f", "n"]])  // never for a song with a server cover
        #expect(await read(Phone([:]), Self.catalog()).covers == ["s": Self.server])  // no picture: none, as before
    }

    /// Offline, "not known" is not "none": the own picture must not take the remembered server cover's place.
    @Test func aSongTheCatalogCouldNotAnswerStaysUnknown() async {
        let phone = Phone(["s": 1, "n": 2, "f": 3]), catalog = Self.catalog()
        catalog.works = false
        let got = await read(phone, catalog)
        #expect(got.covers == ["f": Self.own(3)] && got.unknown == ["s", "n"])
        #expect(phone.asked == [["f"]])
    }

    /// A saved own cover is not Apple's answer: Apple is asked, and its cover wins.
    @Test func aSavedOwnCoverDoesNotStandInForTheCatalog() async {
        let catalog = Self.catalog()
        let got = await read(Phone([:]), catalog, saved: ["s": Self.own(1)])
        #expect(catalog.asked.first == [.id("1")] && got.covers == ["s": Self.server])
    }

    // MARK: - List first

    func early(_ phone: Phone, _ late: ListFirstTests.LateCatalog, _ landed: ListFirstTests.Landed)
        async -> (covers: Reader.Covers, rest: Task<Reader.Covers?, Never>?) {
        await Reader().coversEarly(for: Self.asks, saved: { _ in nil }, now: 0, sleep: { _ in }, own: phone.own(Self.ids),
                                   ask: { await late.ask($0) }, land: landed.land)
    }

    /// The phone's library does not answer: the names come all the same, and its covers land later.
    @Test(.timeLimit(.minutes(1))) func aSlowLookUpDoesNotHoldTheNames() async {
        let phone = Phone(["n": 2, "f": 3], held: true), late = ListFirstTests.LateCatalog(Self.catalog()), landed = ListFirstTests.Landed()
        let names = await early(phone, late, landed)
        #expect(names.rest != nil && names.covers.covers.isEmpty && names.covers.unknown == ["s", "n", "f"])
        await late.until { phone.asked == [["f"]] }
        phone.open()
        await late.until { !landed.parts.isEmpty }
        #expect(landed.parts.first?.covers == ["f": Self.own(3)])  // before the catalog's answer
        await landed.end(names.rest, late)
        #expect(landed.all?.covers == ["s": Self.server, "n": Self.own(2), "f": Self.own(3)] && landed.all?.unknown == [])
        #expect(phone.asked == [["f"], ["n"]])
    }

    @Test func aFastLookUpComesWithTheNames() async {
        let phone = Phone(["n": 2, "f": 3]), catalog = Self.catalog(), landed = ListFirstTests.Landed()
        let never: @Sendable (Duration) async -> Void = { _ in try? await Task.sleep(for: .seconds(3600)) }
        let got = await Reader().coversEarly(for: Self.asks, saved: { _ in nil }, now: 0, sleep: never, own: phone.own(Self.ids),
                                             ask: { catalog.ask($0) }, land: landed.land)
        #expect(got.rest == nil && landed.parts.isEmpty)
        #expect(got.covers.covers == ["s": Self.server, "n": Self.own(2), "f": Self.own(3)] && got.covers.unknown.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func aLogOutDropsAnOwnCoverOnItsWay() async {
        let phone = Phone(["f": 3], held: true), late = ListFirstTests.LateCatalog(Self.catalog()), landed = ListFirstTests.Landed(), reader = Reader()
        let names = await reader.coversEarly(for: Self.asks, saved: { _ in nil }, now: 0, sleep: { _ in }, own: phone.own(Self.ids),
                                             ask: { await late.ask($0) }, land: landed.land)
        await late.until { late.isAsked && !phone.asked.isEmpty }
        reader.forget()
        phone.open()
        await landed.end(names.rest, late)
        #expect(landed.ended && landed.all == nil && landed.parts.isEmpty)
    }

    // MARK: - In the store

    /// `song` with an own cover.
    static func owned(_ song: Track, _ pid: UInt64) -> Track {
        var t = song
        (t.coverID, t.largeCoverID, t.coverUnknown) = (own(pid).small, own(pid).large, false)
        return t
    }
    static func albums(_ tracks: [Track], on platform: Platform = .phone, _ table: CoverIDTable? = nil) -> AppState {
        var s = ListFirstTests.names()
        s.platform = platform
        s.library = []; s.loadedTracks = []
        s.top.loading = true; s.top.token = 2
        if let table { send(&s, .coverIDsRemembered(table)) }
        send(&s, .tracksLoaded(token: 2, playlist: ListFirstTests.list, tracks: tracks))
        send(&s, .coversFound(ListFirstTests.landing(.ended)))
        return s
    }

    /// The album's first song has only its own picture: the album keeps the server cover.
    @Test func anAlbumShowsItsServerCoverFirst() {
        let songs = [Self.owned(Old.songs[0], 1), Old.songs[1], Self.owned(Old.songs[2], 3)]
        let s = Self.albums(songs)
        #expect(s.albumCovers == [Old.album.id: Old.small("a"), Old.other.id: Self.own(3).small])
        #expect(s.albumLargeCovers == [Old.album.id: Old.large("a"), Old.other.id: Self.own(3).large])
        #expect(s.artPool.compactMap(\.coverID) == [Old.small("a"), Self.own(3).small])
        #expect(Playlist.songCover(songs, serverFirst: true)?.small == Old.small("a"))
        #expect(Playlist.songCover([songs[0], songs[2]], serverFirst: true)?.small == Self.own(1).small)
        // The Mac: the first song's cover, as before.
        let mac = Self.albums(songs, on: .mac)
        #expect(mac.albumCovers[Old.album.id] == Self.own(1).small && Playlist.songCover(songs)?.small == Self.own(1).small)
    }

    /// Each song has its own ID for the same picture: the half screen shows one cover for the album.
    @Test func anAlbumOfOwnFilesIsOneCoverOnTheHalfScreen() {
        var s = Self.albums([Self.owned(Old.songs[0], 1), Self.owned(Old.songs[1], 2), Self.owned(Old.songs[2], 3)])
        s.artRow = .album(Old.album.id)
        s.refreshArt()
        #expect(s.mainArt.compactMap(\.coverID) == [Self.own(1).small])
    }

    /// While the album's other covers are on their way, its own picture waits, so it does not change.
    @Test func anOwnCoverWaitsForTheAlbumsServerCover() {
        var s = ListFirstTests.names()
        let first = Self.owned(Old.songs[0], 1)
        send(&s, .coversFound(ListFirstTests.landing(.found, [first, Self.owned(Old.songs[2], 3)])))
        #expect(s.albumCovers == [Old.other.id: Self.own(3).small])
        s.artRow = .album(Old.album.id)
        s.refreshArt()
        #expect(s.mainArt.count == 1 && s.mainArt[0].coverID == nil)  // the empty square, not its own picture (Codex on #1454)
        var failed = s
        send(&s, .coversFound(ListFirstTests.landing(.found, [Old.songs[1]])))
        #expect(s.albumCovers[Old.album.id] == Old.small("a"))
        send(&failed, .coversFound(ListFirstTests.landing(.ended)))  // that song's request failed
        #expect(failed.albumCovers[Old.album.id] == Self.own(1).small)
    }

    /// The cover ID file keeps own covers for a start with no network.
    @Test func anOwnCoverIsRememberedForAStartWithNoNetwork() {
        let before = Self.albums([Self.owned(Old.songs[0], 1), Old.songs[1], Self.owned(Old.songs[2], 3)])
        let after = Self.albums(Old.offline, before.coverIDsToRemember())
        #expect(after.tracks(in: ListFirstTests.list).map(\.coverID) == [Self.own(1).small, Old.small("a"), Self.own(3).small])
        #expect(after.albumLargeCovers == before.albumLargeCovers)
        #expect(after.coversToRemember.allSatisfy { !LibraryCover.isOne($0.coverID) })  // not in the main menu's saved covers
    }

    /// A remembered own cover fills the names, then Apple's answer comes: a server cover takes its
    /// place, a new own picture too, and "no cover" clears it.
    @Test func aRememberedOwnCoverGivesWayToTheAnswer() {
        var s = ListFirstTests.names()
        send(&s, .coverIDsRemembered(Self.albums([Self.owned(Old.songs[0], 1), Self.owned(Old.songs[1], 2), Self.owned(Old.songs[2], 3)]).coverIDsToRemember()))
        #expect(s.tracks(in: ListFirstTests.list).allSatisfy { $0.coverID.map(LibraryCover.isOne) == true })
        send(&s, .coversFound(ListFirstTests.landing(.ended, [Old.songs[0], Self.owned(Old.songs[1], 9)], none: ["b1"])))
        #expect(s.tracks(in: ListFirstTests.list).map(\.coverID) == [Old.small("a"), Self.own(9).small, nil])
    }

    /// An album from outside the library takes its ID from a server cover only (CLA-333).
    @Test func anOwnCoverIsNotAnAlbumsPicture() {
        #expect(OutsideAlbum.picture(Self.own(1).small) == nil && OutsideAlbum.picture(Old.small("a")) != nil)
    }

    @Test func onlyThePhoneDoesThis() {
        #expect(Features(.phone).ownCovers && !Features(.mac).ownCovers && !Features(.macStore).ownCovers)
        #expect(LibraryCover.covers(persistentID: 0xAB) == Self.own(0xAB))
        #expect(LibraryCover.isOne(Self.own(1).small) && !LibraryCover.isOne(Old.small("a")))
    }
}
