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
