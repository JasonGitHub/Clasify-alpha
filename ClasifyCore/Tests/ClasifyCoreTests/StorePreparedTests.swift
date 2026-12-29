import Foundation
import Testing
@testable import ClasifyCore

/// Way A, PR 4 (plan builder2/reads-off-main/pr4-plan.md): a read result reduced on a copy off the
/// main thread gives the same state as the plain send, and the copy is used only when no write
/// came meanwhile.
@MainActor
struct StorePreparedTests {
    static let env = Dependencies(now: { 100 }, random: { _ in 0 })

    /// The phone, Apple Music, a song playing from a read list, one reread and one quiet read open.
    static func start() -> (AppState, String) {
        var s = playing(2)
        s.platform = .phone
        s.service = .appleMusic
        let id = s.loadedTracks.first { !Album.isID($0) } ?? Playlist.likedSongsID
        s.refreshing.insert(id)
        s.refreshing.insert(AppState.readKey(.playlists))
        s.artReads[Playlist.allSongsID] = 7
        return (s, id)
    }

    static func store(_ s: AppState) -> Store {
        Store(player: FakePlayer(), library: FakeLibrary(), state: s, env: env, platform: .phone)
    }

    static func results(_ s: AppState, _ id: String) -> [Action] {
        let tracks = (s.library.first { $0.id == id }?.tracks ?? []).reversed() + [
            Track(id: "applemusic:song:new", title: "New", artist: "A", duration: 60,
                  album: Album(id: "applemusic:album:new", name: "New", artist: "A")),
        ]
        let all = Array(tracks)
        return [
            .tracksRefreshed(playlist: id, tracks: all),
            .artTracksRead(token: 7, playlist: Playlist.allSongsID, tracks: all),
            .playlistsRefreshed(s.library.filter { !Album.isID($0.id) }),
            .tracksLoaded(token: 999, playlist: id, tracks: all),  // stale: no change either way
            .playlistsLoaded(token: 999, playlists: []),
            .artistsLoaded(token: 999, artists: []),
        ]
    }

    @Test func aPreparedResultGivesThePlainState() async {
        let (s, id) = Self.start()
        for action in Self.results(s, id) {
            let plain = Self.store(s), prepared = Self.store(s)
            plain.send(action)
            await prepared.sendPrepared(action)
            #expect(prepared.state == plain.state, "\(Store.caseName(action))")
        }
    }

    @Test func theReduceRunsOffTheMainThreadAndBuildsTheLists() async {
        let (s, id) = Self.start()
        let store = Self.store(s)
        let action = Action.tracksRefreshed(playlist: id, tracks: Self.results(s, id)[0].tracksForTest)
        let (prepared, mark) = await store.prepare(action)
        #expect(!prepared.onMain)
        store.land(action, prepared, since: mark)
        #expect(store.state.albumLists.warmed)  // the first frame builds no album list
    }

    @Test func aWriteMeanwhileSendsTheResultAgain() async {
        let (s, id) = Self.start()
        let action = Self.results(s, id)[0]
        let plain = Self.store(s)
        plain.send(.wheel(1))
        plain.send(action)
        let store = Self.store(s)
        let log = PlayLog()
        log.start()
        store.playLog = log
        let (prepared, mark) = await store.prepare(action)
        store.send(.wheel(1))
        store.land(action, prepared, since: mark)
        #expect(store.state == plain.state)
        #expect(log.text.contains("read prepared: tracksRefreshed"))
        #expect(log.text.contains("sent again after 1 tries, 1 writes meanwhile, first wheel"))
    }

    @Test func aLogOutWhilePreparingDropsTheCopy() async {
        let (s, id) = Self.start()
        let action = Self.results(s, id)[0]
        let plain = Self.store(s)
        let store = Self.store(s)
        let (prepared, mark) = await store.prepare(action)
        // No await from here on: the log-out's own reads (fake library) must not run in one
        // store and not in the other before the two states are compared.
        plain.send(.accountChanged)
        plain.send(action)
        store.send(.accountChanged)
        store.land(action, prepared, since: mark)
        #expect(store.state == plain.state)
        #expect(store.state.library.isEmpty)  // nothing of the old account came back
    }

    @Test func twoPreparedResultsGiveThePlainStateInBothOrders() async {
        let (s, id) = Self.start()
        let results = Self.results(s, id)
        let a = results[0], b = results[1]
        for (first, second) in [(a, b), (b, a)] {
            let plain = Self.store(s)
            plain.send(first)
            plain.send(second)
            let store = Self.store(s)
            let (p1, m1) = await store.prepare(first)
            let (p2, m2) = await store.prepare(second)
            store.land(first, p1, since: m1)  // used
            store.land(second, p2, since: m2)  // a write came: sent again
            #expect(store.state == plain.state)
        }
    }

    /// The copy and the live state share one list cache until a list input is set. Lists built at
    /// the same time on both sides are the lists a fresh state builds.
    @Test func listsBuiltOnTheCopyAndOnMainAtOnceAreTheSame() async {
        let (s, _) = Self.start()
        let fresh = s.library  // a new cache with the same inputs
        var check = s
        check.library = fresh
        let copy = s
        let background = Task.detached { copy.warmLists(); return (copy.albums, copy.coverFlowAlbums) }
        let main = (s.albums, s.coverFlowAlbums)
        let off = await background.value
        #expect(main.0 == check.albums && off.0 == check.albums)
        #expect(main.1 == check.coverFlowAlbums && off.1 == check.coverFlowAlbums)
    }
}

private extension Action {
    var tracksForTest: [Track]? {
        if case .tracksRefreshed(_, let tracks) = self { return tracks }
        return nil
    }
}


/// Way A, PR 5 (plan builder2/reads-off-main/pr5-plan.md, way A): a write meanwhile makes a new
/// copy off the main thread, at most 2 more times, then the plain send. Results land in the order
/// they were sent. The writes are the first writes of Jason's build 150 logs.
@MainActor
struct StorePreparedRetryTests {
    typealias T = StorePreparedTests

    static func writes(_ s: AppState, _ id: String) -> [Action] {
        [
            .select,
            .tick,
            // `.readProgress` was here: off the first read's screen it changes nothing, so it is
            // no longer a write (CLA-393, `StorePreparedProgressTests`).
            .artTracksRead(token: 7, playlist: Playlist.allSongsID, tracks: s.library.first?.tracks ?? []),
            .artistsRefreshed([Playlist(id: "applemusic:artist:a", name: "A", tracks: [])]),
        ]
    }

    static func logged(_ store: Store) -> PlayLog {
        let log = PlayLog()
        log.start()
        store.playLog = log
        return log
    }

    @Test func aWriteOnTheFirstTryIsUsedOnTheSecond() async {
        let (s, id) = T.start()
        let action = T.results(s, id)[0]
        for write in Self.writes(s, id) {
            let plain = T.store(s)
            plain.send(write)
            plain.send(action)
            let store = T.store(s)
            let log = Self.logged(store)
            store.afterPrepare = { [weak store] _, attempt in if attempt == 1 { store?.send(write) } }
            await store.sendPrepared(action)
            let name = Store.caseName(write)
            #expect(store.state == plain.state, "\(name)")
            #expect(log.text.contains("read prepared: tracksRefreshed"), "\(name)")
            #expect(log.text.contains("off main, used on try 2"), "\(name)")
            #expect(store.state.albumLists.warmed, "\(name)")  // the copy's lists came with it
        }
    }

    @Test func aWriteOnEveryTryGivesThePlainSend() async {
        let (s, id) = T.start()
        let action = T.results(s, id)[0]
        let plain = T.store(s)
        for _ in 0..<3 { plain.send(.tick) }
        plain.send(action)
        let store = T.store(s)
        let log = Self.logged(store)
        var tries: [Int] = []
        store.afterPrepare = { [weak store] _, attempt in tries.append(attempt); store?.send(.tick) }
        await store.sendPrepared(action)
        #expect(tries == [1, 2, 3])
        #expect(store.state == plain.state)
        #expect(log.text.contains("sent again after 3 tries, 1 writes meanwhile, first tick"))
    }

    @Test func resultsLandInTheOrderTheyWereSentAlsoWithRetries() async {
        let (s, id) = T.start()
        let results = T.results(s, id)
        let one = results[0], two = results[2]  // tracksRefreshed, then playlistsRefreshed
        let plain = T.store(s)
        plain.send(.tick)
        plain.send(one)
        plain.send(two)
        let store = T.store(s)
        let log = Self.logged(store)
        store.afterPrepare = { [weak store] action, attempt in
            if Store.caseName(action) == "tracksRefreshed", attempt == 1 { store?.send(.tick) }  // result 1 tries again
        }
        let first = Task { await store.sendPrepared(one) }
        let second = Task { await store.sendPrepared(two) }  // ready first if it does not wait
        await first.value
        await second.value
        let lines = log.text.components(separatedBy: "\n").filter { $0.contains("read prepared:") }
        #expect(lines.count == 2)
        #expect(lines.first?.contains("tracksRefreshed") == true)
        #expect(lines.last?.contains("playlistsRefreshed") == true)
        #expect(store.state == plain.state)
    }

    /// The #1490 walk: a quiet reread's result, prepared at the reread's utility priority on a busy
    /// machine, held the line for 15 s, and the songs of the album that was open waited behind it.
    /// Nothing here awaits the quiet task's value: that would raise its priority.
    @Test func aQuietReadsResultDoesNotHoldTheLineAtItsLowPriority() async {
        let (s, id) = T.start()
        let store = T.store(s)
        let priority = await withCheckedContinuation { (seen: CheckedContinuation<TaskPriority, Never>) in
            store.afterPrepare = { [weak store] _, _ in
                store?.afterPrepare = nil
                seen.resume(returning: Task.currentPriority)
            }
            Task(priority: .utility) { await store.sendPrepared(T.results(s, id)[0]) }
        }
        #expect(priority >= .userInitiated)
    }
}

/// CLA-393 (plan builder2/reads-off-main/progress-plan.md): the library reports progress at the
/// end of every list read, so in a reread of all playlists a report comes while the result
/// before it is prepared. A report that changes nothing (any screen but the first read's) is
/// not a write: the copy is still the live state reduced, and it is used on the first try.
@MainActor
struct StorePreparedProgressTests {
    typealias T = StorePreparedTests
    typealias R = StorePreparedRetryTests

    @Test func aProgressThatChangesNothingKeepsTheCopy() async {
        let (s, id) = T.start()
        let action = T.results(s, id)[0]  // tracksRefreshed
        let progress = Action.readProgress("applemusic:playlist:next", done: 40, total: 40, albums: 9)
        let plain = T.store(s)
        plain.send(progress)
        plain.send(action)
        #expect(plain.state.readDone == s.readDone && plain.state.readTotal == s.readTotal)  // a no-op here
        let store = T.store(s)
        let log = R.logged(store)
        var tries: [Int] = []
        store.afterPrepare = { [weak store] _, attempt in
            tries.append(attempt)
            if attempt == 1 { store?.send(progress) }
        }
        await store.sendPrepared(action)
        #expect(tries == [1])
        #expect(log.text.contains("read prepared: tracksRefreshed"))
        #expect(log.text.contains("off main, used on try 1"))
        #expect(store.state == plain.state)
        #expect(store.state.albumLists.warmed)  // the copy's lists came with it
    }

    /// Signed in on the phone with 20,000 songs read (Albums, All and 10 playlists), their lists built.
    nonisolated static func launchedAt20000Songs() -> (AppState, [Playlist]) {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        let lists = library(songs: 20_000, albums: 2_000, playlists: 10)
        s.library = lists
        s.loadedTracks = Set(lists.map(\.id))
        for p in lists { s.readAt[p.id] = 100 }
        s.warmLists()
        return (s, lists)
    }

    /// A big Apple Music library: Albums, All and `playlists` playlists of up to 1,000 songs.
    nonisolated static func library(songs: Int, albums: Int, playlists: Int) -> [Playlist] {
        func small(_ c: String) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Music/\(c)/300x300bb.jpg" }
        func large(_ c: String) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Music/\(c)/640x640bb.jpg" }
        let covers = (0..<albums).map { "1\($0 % 9)6/v4/ab/cd/ef/\(UUID().uuidString.lowercased())/\(196_589 + $0).jpg" }
        let albumList = (0..<albums).map { Album(id: "l.\(UUID().uuidString.prefix(8))", name: "Album name \($0)",
                                                 artist: "Album Artist \($0 % 300)") }
        let tracks = (0..<songs).map { i -> Track in
            let a = i * albums / songs
            return Track(id: "i.\(UUID().uuidString.prefix(14))", title: "A song title of some length \(i)",
                         artist: "Artist Name \(a % 300)", duration: 201.5 + Double(i % 90), coverID: small(covers[a]),
                         album: albumList[a], disc: 1, number: i % 12 + 1, largeCoverID: large(covers[a]))
        }
        var lists = [Playlist(id: Playlist.libraryID, name: "Albums", tracks: tracks),
                     Playlist(id: Playlist.allSongsID, name: "All", tracks: tracks.reversed())]
        for p in 0..<playlists {
            lists.append(Playlist(id: "p.\(UUID().uuidString.prefix(14))", name: "Playlist \(p)",
                                  tracks: Array(tracks.shuffled().prefix(min(songs, 1000))),
                                  coverID: small(covers[p % albums]), largeCoverID: large(covers[p % albums])))
        }
        return lists
    }

    /// Whether two field values are equal: `==` when the value is Equatable, else their descriptions.
    static func same(_ a: Any, _ b: Any) -> Bool {
        func equal<E: Equatable>(_ a: E, _ b: Any) -> Bool { (b as? E).map { a == $0 } ?? false }
        if let a = a as? any Equatable { return equal(a, b) }
        return String(describing: a) == String(describing: b)
    }

    static func ms(since start: ContinuousClock.Instant) -> Double {
        let d = ContinuousClock.now - start
        return Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
    }

    /// CTO on #1142: the cost of the whole-state compare on main, at 20,000 songs (Albums, All
    /// and 10 playlists read, their lists built, a read time per list). A no-op report through
    /// the store is not a write, and the compare after it stops at the shared storage. Printed
    /// next to a compare with an equal state built apart (no shared storage), the cost without it.
    @Test func theCompareAfterANoOpProgressIsCheapAt20000Songs() async {
        // The 20,000-song state is built off the main actor: other tests' main-actor work goes on.
        let (s, lists) = await Task.detached { Self.launchedAt20000Songs() }.value
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: s, env: T.env, platform: .phone)
        let progress = Action.readProgress(lists[5].id, done: 1000, total: 1000, albums: 90)
        // The first send after the store starts writes the state once (a step after the action;
        // its fields are printed): a real write, so it counts. The reports after it change nothing.
        let first = store.state
        store.send(progress)
        let after = Array(Mirror(reflecting: store.state).children)
        // Field by field with `==` where the field is Equatable (shared storage makes that cheap);
        // a description only for the rest. Describing the whole 20,000-song state held the main
        // actor about 10 s on Linux CI, past other tests' 10 s waits (set #1314).
        let changed = Array(Mirror(reflecting: first).children).enumerated().compactMap { i, child -> String? in
            Self.same(child.value, after[i].value) ? nil : child.label
        }
        print("no-op progress, first send after the start changed: \(changed)")
        var times: [Double] = []
        for _ in 0..<21 {
            let before = store.state, mark = store.writes
            store.send(progress)
            #expect(store.writes == mark)  // not a write
            let at = ContinuousClock.now
            let same = Store.changedNothing(progress, from: before, to: store.state, effects: [])
            times.append(Self.ms(since: at))
            #expect(same)
        }
        let median = times.sorted()[times.count / 2]
        var apart = store.state  // the same values in storage of its own: every array and table
        apart.library = apart.library.map { var p = $0; p.tracks = $0.tracks.map { $0 }; return p }
        apart.loadedTracks = Set(apart.loadedTracks.map { $0 })
        apart.readAt = Dictionary(uniqueKeysWithValues: apart.readAt.map { ($0.key, $0.value) })
        let deepAt = ContinuousClock.now
        let deepSame = Store.changedNothing(progress, from: store.state, to: apart, effects: [])
        let deep = Self.ms(since: deepAt)
        print("no-op progress compare at 20000 songs: median \(median) ms, longest \(times.max() ?? 0) ms; with no shared storage \(deep) ms (\(deepSame))")
        #expect(median < 1)
    }

    /// On the first read's screen a report changes the counts: the copy is stale and a new one
    /// is made, as before; the state is the one of the live order (report, then result).
    @Test func aProgressOnTheFirstReadMakesANewCopy() async {
        var s = SetupTests().onColor()
        send(&s, .select, .select, .select, .authDone(token: 2, ok: true), .select, .playlistsRefreshed([]))
        #expect(s.top.screen == .yourMusic && s.top.loading)
        let action = Action.playlistsRefreshed([])
        let progress = Action.readProgress(Playlist.likedSongsID, done: 300, total: 1240, albums: 84)
        let plain = Store(player: FakePlayer(), library: FakeLibrary(), state: s, env: T.env)
        plain.send(progress)
        plain.send(action)
        #expect(plain.state.readDone == 300)
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: s, env: T.env)
        let log = R.logged(store)
        var tries: [Int] = []
        store.afterPrepare = { [weak store] _, attempt in
            tries.append(attempt)
            if attempt == 1 { store?.send(progress) }
        }
        await store.sendPrepared(action)
        #expect(tries == [1, 2])
        #expect(log.text.contains("off main, used on try 2"))
        #expect(store.state == plain.state)
    }

    /// A reread of all playlists: a report after each list read, while the result before it is
    /// prepared. Both results land in the order they were sent, each on its first try.
    @Test func resultsWithProgressBetweenLandInOrderOnTheFirstTry() async {
        let (s, id) = T.start()
        let results = T.results(s, id)
        let one = results[0], two = results[2]  // tracksRefreshed, then playlistsRefreshed
        let progress = Action.readProgress("applemusic:playlist:next", done: 40, total: 40, albums: 9)
        let plain = T.store(s)
        plain.send(progress)
        plain.send(one)
        plain.send(progress)
        plain.send(two)
        let store = T.store(s)
        let log = R.logged(store)
        store.afterPrepare = { [weak store] _, attempt in if attempt == 1 { store?.send(progress) } }
        let first = Task { await store.sendPrepared(one) }
        let second = Task { await store.sendPrepared(two) }
        await first.value
        await second.value
        let lines = log.text.components(separatedBy: "\n").filter { $0.contains("read prepared:") }
        #expect(lines.count == 2)
        #expect(lines.first?.contains("tracksRefreshed") == true)
        #expect(lines.last?.contains("playlistsRefreshed") == true)
        #expect(lines.allSatisfy { $0.contains("used on try 1") })
        #expect(store.state == plain.state)
    }
}
