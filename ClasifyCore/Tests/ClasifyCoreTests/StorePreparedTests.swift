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
        #expect(log.text.contains("sent again, 1 writes meanwhile, first wheel"))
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

/// Way A, PR 5 (plan builder2/reads-off-main/pr5-plan.md): when a write came meanwhile, the result
/// is reduced again on the main actor, and the copy's built lists are kept when no list input
/// changed. The first writes are the 5 of Jason's build 150 logs.
@MainActor
struct StorePreparedListsTests {
    typealias T = StorePreparedTests

    /// The writes that came first between prepare and land in the build 150 logs.
    static func writes(_ s: AppState, _ id: String) -> [(Action, mustReuse: Bool?)] {
        [
            (.select, nil),
            (.tick, true),
            (.readProgress(id, done: 1, total: 2, albums: 1), true),
            (.artTracksRead(token: 999, playlist: Playlist.allSongsID, tracks: []), true),  // an old read: no change
            (.artTracksRead(token: 7, playlist: Playlist.allSongsID, tracks: s.library.first?.tracks ?? []), nil),
            (.artistsRefreshed([Playlist(id: "applemusic:artist:a", name: "A", tracks: [])]), false),
        ]
    }

    @Test func aWriteMeanwhileKeepsTheCopysListsWhenNoListInputChanged() async {
        let (s, id) = T.start()
        let action = T.results(s, id)[0]
        for (write, mustReuse) in Self.writes(s, id) {
            var probe = s
            _ = reduce(&probe, write, T.env)
            let inputChanged = probe.albumLists !== s.albumLists  // a list input's setter ran
            if let mustReuse { #expect(inputChanged != mustReuse, "\(Store.caseName(write))") }
            let plain = T.store(s)
            plain.send(write)
            plain.send(action)
            let store = T.store(s)
            let log = PlayLog()
            log.start()
            store.playLog = log
            let (prepared, mark) = await store.prepare(action)
            store.send(write)
            store.land(action, prepared, since: mark)
            let name = Store.caseName(write)
            #expect(store.state == plain.state, "\(name)")
            #expect((store.state.albumLists === prepared.state.albumLists) == !inputChanged, "\(name)")
            #expect(log.text.contains(inputChanged ? "lists built" : "lists reused"), "\(name)")
            #expect(store.state.albums == plain.state.albums, "\(name)")
            #expect(store.state.coverFlowAlbums == plain.state.coverFlowAlbums, "\(name)")
            #expect(store.state.artistRows == plain.state.artistRows, "\(name)")
        }
    }

    /// The plan's 2 ms gate on check (b): the library compare at 20,000 songs, two equal arrays
    /// with their own storage (as a reduce on main and one on the copy make). The ms goes to the
    /// test output for the CTO; debug builds are slower than the phone's release build.
    @Test func theInputCheckAt20000Songs() {
        func library() -> [Playlist] {
            (0..<20).map { p in
                Playlist(id: "p\(p)", name: "P\(p)", tracks: (0..<1000).map { i in
                    Track(id: "applemusic:song:\(p)-\(i)", title: "Song \(i)", artist: "Artist \(i % 50)", duration: 200,
                          album: Album(id: "applemusic:album:\(p)-\(i / 12)", name: "Album \(i / 12)", artist: "Artist \(i % 50)"))
                })
            }
        }
        let a = library(), b = library()
        var best = Duration.seconds(1)
        var same = false
        for _ in 0..<5 {
            let start = ContinuousClock.now
            same = a == b
            best = min(best, ContinuousClock.now - start)
        }
        #expect(same)
        print("PR5 input check at 20000 songs: \(ReadSteps.text(ReadSteps.ms(best))) ms")
    }
}
