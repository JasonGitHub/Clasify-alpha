import Testing
@testable import ClasifyCore

/// #1463: the list reads of a real phone launch, from `.launch` and the stored sign-in's
/// `.restored`. There the main menu starts the Albums read itself, for its covers. A test that
/// starts signed in with a `.tick` (`ReadAheadTests.launched`) does not see that.
@Suite struct LaunchReadsTests {
    static let all = Playlist.allSongsID, library = Playlist.libraryID, lists = AppState.readKey(.playlists)
    static let playlists = ["A", "B"].map { Playlist(id: "applemusic:playlist:\($0)", name: $0, tracks: []) }
    static func songs(_ names: [String]) -> [Track] {
        names.map {
            Track(id: "applemusic:song:\($0)", title: $0, artist: $0, duration: 30, coverID: "cover-\($0)",
                  album: Album(id: "applemusic:album:l.\($0)", name: $0, artist: $0))
        }
    }
    static let own = songs(["Dog", "Fox"])
    /// The library's songs, and one that only a playlist has.
    static let everything = songs(["Cat", "Dog", "Fox"])

    /// An app that starts with its setup done, before the stored sign-in is back.
    func started(_ platform: Platform = .phone, lastSong: Bool = false) -> AppState {
        var s = AppState(platform: platform)
        s.setupDone = true; s.service = .appleMusic; s.words = .appleMusic
        if lastSong { s.resumeWaiting = ResumeSpot(service: .appleMusic, list: Self.playlists[0].id, track: Self.own[0].id, t: 5) }
        send(&s, .launch, now: 1000)
        return s
    }

    @discardableResult func signIn(_ s: inout AppState) -> [Effect] {
        send(&s, .restored(token: s.authAttempt, ok: true), now: 1000)
    }

    /// The list reads that `fx` starts, in order.
    func reads(_ fx: [Effect]) -> [String] {
        fx.compactMap {
            switch $0 {
            case .readArtTracks(_, let id), .refreshTracks(let id): id
            case .refreshPlaylists: Self.lists
            default: nil
            }
        }
    }

    @discardableResult func answer(_ s: inout AppState, _ id: String, _ tracks: [Track]?, now: Double) -> [Effect] {
        send(&s, .artTracksRead(token: s.artReads[id] ?? -1, playlist: id, tracks: tracks), now: now)
    }

    func openCoverFlow(_ s: inout AppState, now: Double) -> [Effect] {
        s.top.sel = s.rows(for: s.top).firstIndex(of: .coverFlow) ?? -1
        return send(&s, .select, now: now)
    }

    // MARK: Which reads start, and when

    /// Albums starts in the sign-in's step and first, as before; the playlist list and All start
    /// in the same step.
    @Test(arguments: [false, true]) func theAllListReadsWithAlbumsAtARealLaunch(lastSong: Bool) {
        var s = started(lastSong: lastSong)
        #expect(s.top.screen == .main && !s.signedIn && s.artReads.isEmpty && s.refreshing.isEmpty)
        #expect(reads(signIn(&s)) == [Self.library, Self.lists, Self.all])
        #expect(reads(send(&s, .tick, now: 1000.25)).isEmpty)  // once
    }

    @Test func onlyTheReadsThatTheSettingsNeedStart() {
        var s = started(); s.coverFlowShows = .albumsOnly
        #expect(reads(signIn(&s)) == [Self.library, Self.all])
        s = started(); s.songsScope = .libraryOnly
        #expect(reads(signIn(&s)) == [Self.library, Self.lists])
        s = started(.mac)
        #expect(!reads(signIn(&s)).contains(Self.all))
        s = started()
        send(&s, .offline(true), now: 1000)
        #expect(reads(signIn(&s)).isEmpty)
    }

    /// The main menu's covers come from the Albums answer, also while the two other reads run.
    @Test func theMainMenuCoversDoNotWaitForTheOtherReads() {
        var s = started()
        signIn(&s)
        #expect(s.mainArt.isEmpty)
        answer(&s, Self.library, Self.own, now: 1001)
        #expect(!s.mainArt.isEmpty && s.artReads[Self.all] != nil && s.refreshing.contains(Self.lists))
    }

    /// In each order of the answers, no list is read twice, and Cover Flow opens at once after them.
    @Test(arguments: [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]])
    func noListReadsTwiceAtANormalLaunch(order: [Int]) {
        var s = started(), started = reads(signIn(&s))
        for (i, which) in order.enumerated() {
            let now = 1001 + Double(i)
            let fx = switch which {
            case 0: answer(&s, Self.library, Self.own, now: now)
            case 1: send(&s, .playlistsRefreshed(Self.playlists), now: now)
            default: answer(&s, Self.all, Self.everything, now: now)
            }
            started += reads(fx) + reads(send(&s, .tick, now: now + 0.25))
        }
        #expect(s.playlistsLoaded && s.loadedTracks.isSuperset(of: [Self.library, Self.all]))
        started += reads(openCoverFlow(&s, now: 1004))
        #expect(s.top.screen == .coverFlow && !s.top.loading)
        #expect(s.coverFlowAlbums.map(\.name) == ["A", "B", "Cat", "Dog", "Fox"])
        for id in [Self.library, Self.lists, Self.all] { #expect(started.filter { $0 == id }.count == 1, "\(id)") }
    }

    /// A read that fails starts no loop, and a failed Albums read is tried once more, as before.
    @Test func failedReadsStartNoLoop() {
        var s = started(), later: [String] = []
        signIn(&s)
        later += reads(send(&s, .playlistsRefreshed(nil), now: 1001)) + reads(send(&s, .tick, now: 1001.25))
        later += reads(answer(&s, Self.all, nil, now: 1002)) + reads(send(&s, .tick, now: 1002.25))
        #expect(later.isEmpty)  // Albums still reads
        let again = reads(answer(&s, Self.library, nil, now: 1003))
        #expect(again == [Self.library, Self.lists])  // All failed: not tried again
        send(&s, .playlistsRefreshed(nil), now: 1004)
        #expect(!reads(answer(&s, Self.library, nil, now: 1005)).contains(Self.library))
    }

    // MARK: "Covers came late": every list is stale while the first reads run

    /// Cover Flow opens before All is in, waits for it, then shows. The rereads that come after
    /// it bring no loading screen, and each cover keeps its place.
    @Test func lateCoversDoNotMoveAnOpenCoverFlow() {
        var s = started()
        signIn(&s)
        answer(&s, Self.library, Self.own, now: 1001)
        _ = openCoverFlow(&s, now: 1001.5)
        #expect(s.top.loading && s.coverFlowHoldAt == 1001.5)
        send(&s, .libraryStale, now: 1002)
        send(&s, .playlistsRefreshed(Self.playlists), now: 1002)
        let after = reads(answer(&s, Self.all, Self.everything, now: 1003))
        #expect(after.contains(Self.all))  // read again, in the background
        #expect(!s.top.loading && s.coverFlowHoldAt == nil)
        let places = s.coverFlowAlbums.map(\.id), place = s.top.sel
        #expect(places.count == 5)

        func stays(_ step: String) {
            #expect(s.top.screen == .coverFlow && !s.top.loading && s.coverFlowHoldAt == nil, "\(step)")
            #expect(s.coverFlowAlbums.map(\.id) == places && s.top.sel == place, "\(step)")
        }
        var withCovers = Self.playlists
        for i in withCovers.indices { withCovers[i].coverID = "list-\(i)" }
        send(&s, .playlistsRefreshed(withCovers), now: 1004); stays("playlist list again")
        // Albums can read twice more: the change came while the held screen counted as loading.
        for i in 0..<4 where !s.refreshing.isEmpty {
            let now = 1005 + Double(i)
            for id in [Self.library, Self.all] where s.refreshing.contains(id) {
                send(&s, .tracksRefreshed(playlist: id, tracks: id == Self.all ? Self.everything : Self.own), now: now); stays("\(id) \(i)")
            }
            send(&s, .tick, now: now + 0.25); stays("tick \(i)")
        }
        #expect(s.refreshing.isDisjoint(with: [Self.lists, Self.library, Self.all]))
        #expect(s.library.contains { $0.coverID == "list-0" })
    }
}

extension LaunchReadsTests {
    /// The play log of a start through the store: "Songs (All)" starts beside Albums, before any answer.
    @MainActor @Test func theLogShowsAllBesideAlbums() async {
        let library = FakeLibrary()
        library.words = .appleMusic
        var s = started()
        s.stack = [Frame(screen: .login)]; s.restoring = false
        let store = Store(player: FakePlayer(), library: library, state: s, env: Dependencies(now: { 1000 }, random: { _ in 0 }), platform: .phone)
        store.playLog = PlayLog()
        store.playLog.start()
        store.send(.launch)
        for _ in 0..<200 where !store.playLog.text.contains("quiet read done") { await Task.yield() }
        let starts = store.playLog.text.split(separator: "\n").compactMap { line in
            line.range(of: "quiet read start ").map { String(line[$0.upperBound...]) }
        }
        #expect(Array(starts.prefix(3)) == ["Albums", "playlist list", "Songs (All)"], "\(store.playLog.text)")
    }
}
