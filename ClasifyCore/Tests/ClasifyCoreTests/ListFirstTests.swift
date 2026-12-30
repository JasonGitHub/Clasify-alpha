import Foundation
import Testing
@testable import ClasifyCore

/// #1425 part 2: the list shows with its names, and the covers come after them.
@MainActor @Suite struct ListFirstTests {
    typealias Reader = CatalogCoverReader

    /// A fake catalog that answers each ask only when the test says so.
    @MainActor final class LateCatalog {
        let catalog: CatalogCoverReaderTests.FakeCatalog
        private var waiting: [CheckedContinuation<Void, Never>] = []
        init(_ catalog: CatalogCoverReaderTests.FakeCatalog) { self.catalog = catalog }
        var isAsked: Bool { !waiting.isEmpty }

        func ask(_ keys: [CatalogKey]) async -> CatalogAnswer {
            await withCheckedContinuation { waiting.append($0) }
            return catalog.ask(keys)
        }
        /// Answers the ask that waits, and waits for the reader to go on.
        func answer() async {
            await until { isAsked }
            waiting.removeFirst().resume()
            for _ in 0..<20 { await Task.yield() }
        }
        func until(_ done: () -> Bool) async {
            for _ in 0..<10_000 where !done() { await Task.yield() }
        }
    }

    @MainActor final class Landed {
        var parts: [Reader.Covers] = [], all: Reader.Covers?, ended = false
        func land(_ part: Reader.Covers) { parts.append(part) }
        /// The catalog answers each ask until the read ends.
        func end(_ rest: Task<Reader.Covers?, Never>?, _ late: LateCatalog) async {
            guard let rest else { return }
            Task { all = await rest.value; ended = true }
            while !ended {
                await late.until { late.isAsked || ended }
                if !ended { await late.answer() }
            }
        }
    }

    /// 1,000 songs on 100 albums; the wait for covers ends at once.
    func early(_ late: LateCatalog, _ songs: [Reader.Song], _ landed: Landed, reader: Reader = Reader(),
               saved: [String: CatalogCover] = [:], wanted: [String] = []) async -> (covers: Reader.Covers, rest: Task<Reader.Covers?, Never>?) {
        await reader.coversEarly(for: songs, saved: { saved[$0] }, now: 0, sleep: { _ in }, wanted: { wanted },
                                 ask: { await late.ask($0) }, land: landed.land)
    }

    /// Red on main's way: the read waits for every cover, so this never got its names.
    @Test(.timeLimit(.minutes(1))) func theNamesComeBeforeTheCatalogAnswers() async {
        let (songs, catalog) = CatalogCoverReaderTests.library(1_000)
        let late = LateCatalog(catalog), landed = Landed()
        var names: (covers: Reader.Covers, rest: Task<Reader.Covers?, Never>?)?
        let read = Task { names = await early(late, songs, landed) }
        await late.until { late.isAsked && names != nil }
        #expect(names?.rest != nil)
        #expect(names?.covers.covers.isEmpty == true && names?.covers.unknown.count == 1_000)
        #expect(landed.parts.isEmpty && catalog.requests == 0)
        await read.value
        await landed.end(names?.rest, late)
        let all = await Reader().covers(for: songs, saved: { _ in nil }, now: 0) { catalog.ask($0) }
        #expect(landed.all == all)
    }

    @Test(.timeLimit(.minutes(1))) func everyAlbumsFirstSongIsAskedBeforeTheRestAndTheWantedOnesFirst() async {
        let (songs, catalog) = CatalogCoverReaderTests.library(7_000)  // 700 albums
        let late = LateCatalog(catalog), landed = Landed()
        await landed.end(await early(late, songs, landed, wanted: ["i.6005", "i.6010", "gone"]).rest, late)
        #expect(catalog.asked.map(\.count) == [100, 500, 101, 6_299])
        #expect(catalog.asked[0].prefix(4) == [.id("6005"), .id("6010"), .id("0"), .id("10")])
        #expect(landed.parts.map(\.covers.count) == [100, 500, 101] && landed.all?.covers.count == 7_000)
        #expect(Set(catalog.asked.joined()).count == 7_000)  // each song once
    }

    @Test func coversThatComeInTimeComeWithTheNames() async {
        let (songs, catalog) = CatalogCoverReaderTests.library(30)
        let landed = Landed(), never: @Sendable (Duration) async -> Void = { _ in try? await Task.sleep(for: .seconds(3600)) }
        let got = await Reader().coversEarly(for: songs, saved: { _ in nil }, now: 0, sleep: never, ask: { catalog.ask($0) }, land: landed.land)
        let plain = await Reader().covers(for: songs, saved: { _ in nil }, now: 0) { catalog.ask($0) }
        #expect(got.rest == nil && got.covers == plain && landed.parts.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func savedCoversComeWithTheNamesAndTheirAlbumsAreNotAskedFirst() async {
        let (songs, catalog) = CatalogCoverReaderTests.library(30)
        let late = LateCatalog(catalog), landed = Landed()
        let names = await early(late, songs, landed, saved: ["i.5": CatalogCoverReaderTests.cover("p0")])
        #expect(names.covers.covers == ["i.5": CatalogCoverReaderTests.cover("p0")] && names.covers.unknown.count == 29)
        await landed.end(names.rest, late)
        #expect(catalog.asked.first == [.id("10"), .id("20")])
    }

    @Test(.timeLimit(.minutes(1))) func aFailedRequestLeavesOnlyItsSongsUnknown() async {
        let (songs, catalog) = CatalogCoverReaderTests.library(30)
        let late = LateCatalog(catalog), landed = Landed()
        catalog.works = false
        let names = await early(late, songs, landed)
        await late.answer()  // the three albums' first songs
        catalog.works = true
        await landed.end(names.rest, late)
        #expect(landed.all?.unknown == ["i.0", "i.10", "i.20"] && landed.all?.covers.count == 27)
    }

    @Test(.timeLimit(.minutes(1))) func aLogOutDropsTheCoversOnTheirWay() async {
        let (songs, catalog) = CatalogCoverReaderTests.library(30)
        let late = LateCatalog(catalog), landed = Landed(), reader = Reader()
        let names = await early(late, songs, landed, reader: reader)
        await late.until { late.isAsked }
        reader.forget()
        await landed.end(names.rest, late)
        #expect(landed.ended && landed.all == nil && landed.parts.isEmpty && !late.isAsked && catalog.asked.count == 1)
    }

    // MARK: - In the store

    typealias Old = RememberedCoverIDTests
    static let list = Playlist.libraryID
    static func landing(_ step: CoverLanding.Step, _ songs: [Track] = [], none: Set<String> = []) -> CoverLanding {
        CoverLanding(list: list, step: step, covers: Dictionary(uniqueKeysWithValues: songs.compactMap { t in
            t.coverID.map { (t.id, CatalogCover(small: $0, large: t.largeCoverID ?? $0)) }
        }), none: none)
    }

    /// Albums open on the iPhone, the names in at 100 s and no cover yet.
    static func names(on: Bool = true) -> AppState {
        var s = AppState(platform: .phone)
        s.listFirstOff = !on
        s.setupDone = true; s.signedIn = true; s.service = .appleMusic; s.words = .appleMusic
        var albums = Frame(screen: .albums)
        albums.loading = true; albums.token = 1
        s.stack = [Frame(screen: .main), albums]
        send(&s, .coversFound(landing(.started)), now: 90)
        send(&s, .tracksLoaded(token: 1, playlist: list, tracks: Old.offline), now: 100)
        return s
    }

    @Test func aCoverLandsBySongIDAndNoRowIDOrQueueChanges() {
        var s = Self.names()
        s.current = TrackRef(playlist: Self.list, track: "a2")
        s.top.sel = 1
        let before = s
        #expect(before.albums.map(\.id) == [Old.album.id, Old.other.id] && before.albumCovers.isEmpty)
        #expect(send(&s, .coversFound(Self.landing(.found, [Old.songs[2]])), now: 101) == [])  // nothing to the player: its queue stays
        #expect(s.albumCovers == [Old.other.id: Old.small("b")])
        #expect(s.albumLargeCovers == [Old.other.id: Old.large("b")])
        #expect(send(&s, .coversFound(Self.landing(.ended, Old.songs)), now: 102) == [])
        #expect(s.albumCovers == Old.covers)
        #expect(s.albums == before.albums && s.stack == before.stack && s.current == before.current)
        #expect(s.tracks(in: Self.list) == Old.songs && !s.tracks(in: Self.list).contains(where: \.coverUnknown))
        #expect(s.readAt == before.readAt)
    }

    @Test func aKnownCoverStaysAndASongAppleHasNoCoverForIsAnswered() {
        var s = Self.names()
        send(&s, .coversFound(Self.landing(.found, [Old.songs[0]])))
        var other = Old.songs[0]
        other.coverID = Old.small("new")
        send(&s, .coversFound(Self.landing(.ended, [other], none: ["b1"])))
        let songs = s.tracks(in: Self.list)
        #expect(songs.map(\.coverID) == [Old.small("a"), nil, nil] && songs.map(\.coverUnknown) == [false, true, false])
    }

    /// The names, then every cover.
    static var landed: AppState {
        var s = names()
        send(&s, .coversFound(landing(.ended, Old.songs)))
        return s
    }

    /// The part and the names go to the store on their own ways, so the part can be first.
    @Test func aCoverThatLandsJustBeforeTheNamesIsNotLost() {
        var s = Self.names()
        s.library = []; s.loadedTracks = []
        s.top.loading = true; s.top.token = 2
        send(&s, .coversFound(Self.landing(.ended, Array(Old.songs.prefix(2)), none: ["b1"])))
        send(&s, .tracksLoaded(token: 2, playlist: Self.list, tracks: Old.offline))
        #expect(s.albumCovers == [Old.album.id: Old.small("a")])
        // Apple has no cover for b1: a cover saved from an old launch does not come back (Codex on #1432).
        send(&s, .coverIDsRemembered(Self.landed.coverIDsToRemember()))
        #expect(s.albumCovers == [Old.album.id: Old.small("a")] && !s.tracks(in: Self.list).contains(where: \.coverUnknown))
    }

    /// Another list's read starts between the last part and the names (Codex on #1432).
    @Test func anotherReadsStartKeepsTheAnswersOfAListWithNoNamesYet() {
        var s = Self.names()
        s.library = []; s.loadedTracks = []
        s.top.loading = true; s.top.token = 2
        send(&s, .coversFound(Self.landing(.ended, Array(Old.songs.prefix(2)), none: ["b1"])))
        send(&s, .coversFound(CoverLanding(list: "other", step: .started)))
        send(&s, .tracksLoaded(token: 2, playlist: Self.list, tracks: Old.offline))
        #expect(s.albumCovers == [Old.album.id: Old.small("a")] && !s.tracks(in: Self.list).contains(where: \.coverUnknown))
        send(&s, .coversFound(CoverLanding(list: "third", step: .started)))
        #expect(s.coverReads.answers.isEmpty)  // the names took them in
    }

    /// The half screen: a row whose cover is on its way shows the empty square, then its cover.
    @Test func theHalfScreenShowsTheSquareUntilTheCoverLands() {
        func turn(_ s: inout AppState, to album: Album) { s.artRow = .album(album.id); s.refreshArt() }
        var s = Self.names()
        let last = Track(id: "z", title: "z", artist: "z", duration: 1, coverID: "last")
        s.mainArt = [last]
        turn(&s, to: Old.other)
        #expect(s.mainArt.map(\.id) == ["b1"] && s.mainArt.map(\.coverID) == [nil])
        send(&s, .coversFound(Self.landing(.found, [Old.songs[2]])))
        #expect(s.mainArt.map(\.coverID) == [Old.small("b")])
        turn(&s, to: Old.album)
        #expect(s.mainArt.map(\.coverID) == [nil])
        // As built: no covers on their way (offline), the switch off, or Apple has none for it.
        var ended = Self.names(), off = Self.names(on: false), none = Self.names()
        send(&ended, .coversFound(Self.landing(.ended)))
        send(&none, .coversFound(Self.landing(.found, none: ["b1"])))
        // The switch off: no covers are ever on their way (`land` takes none), so no song waits for one.
        #expect(off.coverReads.running.isEmpty && off.songWaitingForCover(off.tracks(in: Self.list)) == nil)
        for var state in [ended, off, none] {
            state.mainArt = [last]
            turn(&state, to: Old.other)
            #expect(state.mainArt == [last])
        }
    }

    /// The same with the wheel: from an album that shows its cover to one whose cover is on its way,
    /// and back. The panel's own test is `ListFirstHalfScreenTests`.
    @Test func theWheelTurnsFromACoverToTheSquareAndBack() {
        var s = Self.names(), now = 200.0
        func turn(_ by: Int) {
            send(&s, .wheel(by), now: now)
            send(&s, .tick, now: now + 1)  // the panel follows the row after `artDelay`
            now += 5
        }
        send(&s, .coversFound(Self.landing(.found, [Old.songs[0]])), now: 199)
        let own = s.albums.firstIndex { $0.id == Old.album.id }!, step = own == 0 ? 1 : -1
        s.top.sel = own; s.artRow = .album(Old.album.id); s.refreshArt()
        #expect(s.mainArt.map(\.coverID) == [Old.songs[0].coverID] && s.mainArt.first?.coverID != nil)
        turn(step)
        #expect(s.albums[s.top.sel].id == Old.other.id && s.mainArt.map(\.coverID) == [nil])
        turn(-step)
        #expect(s.mainArt.map(\.coverID) == [Old.songs[0].coverID])
    }

    @Test func withTheSwitchOffOrAfterASignOutNothingLands() {
        var off = Self.names(on: false)
        let before = off
        send(&off, .coversFound(Self.landing(.ended, Old.songs)))
        #expect(off == before && off.albumCovers.isEmpty)
        var out = Self.names()
        send(&out, .expire)
        #expect(out.coverReads == CoverReads())
        send(&out, .coversFound(Self.landing(.ended, Old.songs)))
        #expect(out.coverReads == CoverReads())
        #expect(Features(.phone).listFirst && !Features(.mac).listFirst)
    }

    /// The cover ID file: one write after the last part, none for a part.
    @Test func theCoverIDsAreWrittenOnceAfterTheLastPart() {
        var s = Self.names(), writes = CoverIDWrites()
        writes.launchRead(nil)
        #expect(writes.step(s, now: 200) == .none)
        send(&s, .coversFound(Self.landing(.found, [Old.songs[0]])))
        #expect(writes.step(s, now: 300) == .none)
        var leaves = writes
        #expect(leaves.step(s, now: 300, leaving: true) == .write(s.coverIDsToRemember()))  // the app leaves the front
        #expect(leaves.step(s, now: 310, leaving: true) == .none)  // nothing new
        send(&s, .coversFound(Self.landing(.found, [Old.songs[1]])))
        #expect(leaves.step(s, now: 320, leaving: true) == .write(s.coverIDsToRemember()))  // leaves again (Codex on #1432)
        send(&s, .coversFound(Self.landing(.ended, Old.songs)))
        #expect(writes.step(s, now: 400) == .write(s.coverIDsToRemember()))
        #expect(s.coverIDsToRemember().songCount == 3)
        #expect(writes.step(s, now: 500) == .none)
        #expect(leaves.step(s, now: 400) == .write(s.coverIDsToRemember()))
    }

    @Test func theLogSaysWhenTheNamesShowAndWhenAllCoversAreIn() {
        var before = Self.names()
        before.loadedTracks = []
        var s = Self.names()
        let read = Action.tracksLoaded(token: 1, playlist: Self.list, tracks: Old.offline)
        #expect(s.coverReadLine(read, before: before, now: 98.5) == "names shown \(Playlist.logName(Self.list)): 3 songs, 0 covers, 3 not known, 8500 ms")
        #expect(s.coverReadLine(read, before: s, now: 99) == nil)  // a reread
        let old = s, last = Action.coversFound(Self.landing(.ended, Old.songs))
        send(&s, last, now: 101)
        #expect(s.coverReadLine(last, before: old, now: 101) == "all covers known \(Playlist.logName(Self.list)): 3 songs, 3 covers, 0 not known, 11000 ms")
    }

    /// The early return in `libraryJoins` gives what `LibraryJoin.joins` gives with no outside
    /// songs, and with some the result is the same as before.
    @Test func theJoinsAreTheSameWithAndWithoutPlaylistSongs() {
        let tests = LibraryJoinTests()
        for playlist in [[], LibraryJoinTests.f1Playlist, LibraryJoinTests.playlist, [LibraryJoinTests.blue]] {
            let s = tests.state(playlist: playlist)
            #expect(s.albumsHaveAll)
            let own = Set(LibraryJoinTests.library.compactMap { $0.album?.id })
            let outside = playlist.filter { $0.album.map { !own.contains($0.id) } ?? false }
            #expect(s.libraryJoins == LibraryJoin.joins(library: LibraryJoinTests.library, outside: outside))
            #expect(s.libraryJoins.isEmpty == outside.isEmpty)
        }
    }

    // MARK: - The library's read (`ListFirst`)

    @MainActor final class FakeRead {
        let first: ListFirst, reader = Reader(), late: LateCatalog, songs: [Reader.Song]
        var landings: [CoverLanding] = [], settled: [Track]?, names: [Track]?
        var fullWorks = true
        /// `with`: another list of the same library.
        init(_ count: Int, with other: FakeRead? = nil) {
            first = other?.first ?? ListFirst()
            let (songs, catalog) = CatalogCoverReaderTests.library(count)
            self.songs = songs; late = LateCatalog(catalog)
            guard other == nil else { return }
            first.isOn = true
            first.land = { [unowned self] in landings.append($0) }
        }
        func tracks(_ covers: Reader.Covers) -> [Track] {
            songs.map { Track(id: "p:" + $0.id, title: $0.id, artist: "x", duration: 1, coverID: covers.covers[$0.id]?.small,
                              largeCoverID: covers.covers[$0.id]?.large, coverUnknown: covers.unknown.contains($0.id)) }
        }
        func read(_ list: String = ListFirstTests.list, whole: Bool = false, after: String? = nil) async throws {
            names = try await first.read(list, prefix: "p:", whole: whole, after: after, names: { early in
                let got = await self.reader.coversEarly(for: self.songs, saved: { _ in nil }, now: 0, sleep: { _ in }, wanted: early.wanted,
                                                        ask: { await early.turn(); return await self.late.ask($0) }, land: early.found)
                early.rest = got.rest
                return self.tracks(got.covers)
            }, full: {
                guard self.fullWorks else { return nil }
                return self.tracks(await self.reader.covers(for: self.songs, saved: { _ in nil }, now: 0) { self.late.catalog.ask($0) })
            }, settled: { self.settled = $0 })
        }
    }

    @Test(.timeLimit(.minutes(1))) func theLibraryGivesItsNamesThenItsCoversAndThenTheFullList() async throws {
        let read = FakeRead(200)
        read.first.wanted = { ["p:i.105", "other:1"] }
        #expect(read.first.isFirst(Self.list))
        try await read.read()
        #expect(!read.first.isFirst(Self.list))  // a reread waits for its covers
        #expect(read.names?.count == 200 && read.landings.map(\.step) == [.started] && read.settled == nil)
        var waited = false
        let needsAll = Task { await read.first.settled(); waited = true }
        await read.late.answer()
        #expect(read.late.catalog.asked[0].first == .id("105"))
        #expect(!waited && read.landings.last?.step == .found && read.landings.last?.covers["p:i.105"] == CatalogCoverReaderTests.cover("p10"))
        await read.late.answer()
        await needsAll.value
        #expect(read.landings.map(\.step) == [.started, .found, .ended] && read.landings.last?.covers.count == 200)
        #expect(read.settled?.allSatisfy { $0.coverID != nil } == true)
        #expect(Set(read.late.catalog.asked.joined()).count == 200 && read.late.catalog.asked.joined().count == 200)  // the full list asks nothing
    }

    /// A list with playlist songs: the store gets the whole list too, and the songs' covers are asked
    /// after the library's.
    @Test(.timeLimit(.minutes(1))) func aListWithPlaylistSongsGivesTheWholeListAndLetsTheLibraryGoFirst() async throws {
        let library = FakeRead(30), all = FakeRead(20, with: library), id = Playlist.allSongsID
        try await library.read()
        try await all.read(id, whole: true, after: Self.list)
        #expect(all.names?.count == 20 && library.landings.map(\.step) == [.started, .started])  // the names do not wait
        await library.late.until { library.late.isAsked }
        for _ in 0..<50 { await Task.yield() }
        #expect(!all.late.isAsked)
        for read in [library, library, all, all] { await read.late.answer() }  // each: the albums' first songs, the rest
        await library.first.settled()
        let ends = library.landings.filter { $0.step == .ended }
        #expect(ends.map(\.list) == [Self.list, id])
        #expect(ends[0].tracks == nil)  // its album IDs are Apple's
        #expect(ends[1].tracks == all.settled && all.settled?.count == 20)
        #expect(await !library.first.settled(id))  // nothing on its way now
    }

    /// Every song of All is in the library, so it asks nothing itself: it still ends after the
    /// library's covers (Codex on #1436).
    @Test(.timeLimit(.minutes(1))) func aListWithNothingToAskEndsAfterTheLibrary() async throws {
        let library = FakeRead(30), all = FakeRead(0, with: library), id = Playlist.allSongsID
        try await library.read()
        try await all.read(id, whole: true, after: Self.list)
        for _ in 0..<50 { await Task.yield() }
        #expect(all.settled == nil && !library.landings.contains { $0.step == .ended })
        await library.late.answer()
        await library.late.answer()
        await library.first.settled()
        #expect(library.landings.filter { $0.step == .ended }.map(\.list) == [Self.list, id] && all.settled != nil)
    }

    @Test(.timeLimit(.minutes(1))) func aFullListThatFailsEndsTheReadWithNoList() async throws {
        let read = FakeRead(20)
        read.fullWorks = false
        try await read.read(whole: true)
        await read.late.answer()
        await read.late.answer()
        await read.first.settled()
        #expect(read.landings.last == CoverLanding(list: Self.list, step: .ended) && read.settled == nil)
    }

    @Test func aListReadAgainIsNoFirstRead() {
        let first = ListFirst()
        first.isOn = true
        #expect(first.isFirst("p"))
        first.notFirst("p")
        #expect(!first.isFirst("p") && first.isFirst("q"))
    }

    @Test(.timeLimit(.minutes(1))) func aLogOutEndsTheReadAndTheNextOneIsAFirstRead() async throws {
        let read = FakeRead(200)
        try await read.read()
        await read.late.until { read.late.isAsked }
        read.reader.forget(); read.first.forget()
        await read.late.answer()
        await read.first.settled()
        #expect(read.landings.map(\.step) == [.started] && read.settled == nil && read.first.isFirst(Self.list))
    }

    @Test func aFailedReadEndsAndTheNextOneIsAFirstRead() async {
        struct Failed: Error {}
        let read = FakeRead(1)
        await #expect(throws: Failed.self) {
            _ = try await read.first.read(Self.list, prefix: "p:", names: { _ in throw Failed() }, full: { [] }, settled: { _ in })
        }
        #expect(read.landings.map(\.step) == [.started, .ended] && read.first.isFirst(Self.list))
        read.first.isOn = false
        #expect(!read.first.isFirst(Self.list))
    }

    @Test func theWantedSongsAreThePlayingOneAndTheAlbumsAroundTheSelection() {
        var s = Self.names()
        s.current = TrackRef(playlist: Self.list, track: "a2")
        s.top.sel = 1
        #expect(s.coversWantedFirst == ["a2", "b1", "a1"])
        s.stack = [Frame(screen: .main)]
        #expect(s.coversWantedFirst == ["a2"])
    }

    @Test func theStoreLandsThePartsInOrder() async {
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: Self.names(), platform: .phone)
        store.land(Self.landing(.found, [Old.songs[2]]))
        store.land(Self.landing(.ended, Old.songs))
        for _ in 0..<2_000 where !store.state.coverReads.running.isEmpty { try? await Task.sleep(for: .milliseconds(2)) }
        #expect(store.state.coverReads.ended == 1)
        #expect(store.state.tracks(in: Self.list).map(\.coverID) == Old.songs.map(\.coverID))
    }

    /// The first run's tiles take their covers from the first library read, so from its landings too.
    @Test func theFirstRunsTilesTakeTheCoversThatLand() {
        var s = Self.names()
        s.firstRunBox.value.startAt = 95
        s.stack = [Frame(screen: .yourMusic)]
        AppState.$firstRunFadeOn.withValue(true) {
            #expect(s.firstRunRuns && s.firstRunBox.value.albums.isEmpty)
            send(&s, .coversFound(Self.landing(.found, [Old.songs[2]])), now: 101)
            #expect(s.firstRunBox.value.albums.map(\.cover) == [Old.small("b")])
        }
    }
}
