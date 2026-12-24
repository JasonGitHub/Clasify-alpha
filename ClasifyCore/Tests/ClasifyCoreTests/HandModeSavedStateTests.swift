import Synchronization
import Testing
@testable import ClasifyCore

/// #1292 (CTO, 15:44 JST 12-24): Jason saw "Can’t reach Apple Music" in the Simulator's fake
/// music mode (`-FakeMusic`) on main f9e01c2. After he removed the app and pressed Run again,
/// fake music worked; before that he saw no welcome screen, so an earlier install's saved state
/// took part. These tests start the phone's store as `PhoneModel` does in hand mode (the hand
/// library: every read answers, never nil) on each kind of saved state an earlier run can leave
/// in UserDefaults, and look for any Can't Reach look (a frame's error, the inner display's
/// `innerLook` and `innerPage`, the "Can’t reach" toast) and for an empty or wrong first screen.
/// The store's part only: `PhoneModel` glue (the real `DownloadedRead`, the files in Caches) is
/// not in Core.
@Suite struct HandModeSavedStateTests {
    final class Clock: Sendable {
        let time = Mutex(100.0)
        var now: Double { time.withLock { $0 } }
        func wait(_ seconds: Double) { time.withLock { $0 += seconds } }
    }

    /// As `SimHandLibrary` (ClasifyPhone/SimHand.swift): three albums, two playlists. An album ID
    /// gives its songs (an unknown one none), a playlist ID of ours its songs, an artist none,
    /// any other list every song. No read fails.
    @MainActor final class HandLibrary: Library {
        static let albums = (0..<3).map { Album(id: "applemusic:album:sh\($0)", name: "Album \($0)", artist: "Artist \($0)") }
        static let songs: [Track] = (0..<9).map { n in
            Track(id: "applemusic:song:sh\(n)", title: "Song \(n)", artist: "Artist \(n / 3)", duration: 180,
                  coverID: "https://is1-ssl.mzstatic.com/image/thumb/x\(n / 3)/300x300bb.jpg", album: albums[n / 3])
        }
        static let lists = (0..<2).map { Playlist(id: "applemusic:playlist:sh\($0)", name: "List \($0)", tracks: [], trackCount: 3) }

        static func contextSongs(_ id: String) -> [Track] {
            if Album.isID(id) { return Album.songs(id, in: songs) }
            if let p = lists.firstIndex(where: { $0.id == id }) { return Array(songs[(p * 3)..<(p * 3 + 3)]) }
            if Playlist.isArtistID(id) { return [] }
            return songs
        }

        var words: LibraryWords { .appleMusic }
        var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)?
        func playlists() async -> [Playlist]? { Self.lists }
        func rereadPlaylists() async -> [Playlist]? { Self.lists }
        func tracks(of playlist: String) async -> [Track]? { Self.contextSongs(playlist) }
        func reread(_ playlist: String) async -> [Track]? { Self.contextSongs(playlist) }
        func track(_ id: String) async -> Track? { Self.songs.first { $0.id == id } }
        func prefetch() async -> LibraryCount { LibraryCount(playlists: Self.lists, songs: Self.songs) }
        func logIn(page: String?) async -> LoginResult { .ok }
        func cancelLogIn() async {}
        func restoreSession() async -> LoginResult { .ok }
        func logOut() {}
    }

    /// What an earlier run can leave in UserDefaults.
    struct Saved: CustomTestStringConvertible, Sendable {
        var name: String
        var values: [String: String]
        /// The network path that `startDevice` gives at once (nil: none came yet).
        var path: Bool? = true
        var testDescription: String { name }
    }

    static let setUp = ["setup.done": "true", "arrive.done": "true"]
    /// The 12-23 hand library had 80 albums: its album sh60 and song sh700 are not in today's.
    static let oldFakeSpot = ["resume.service": "Apple Music", "resume.list": "applemusic:album:sh60",
                              "resume.track": "applemusic:song:sh700", "resume.t": "42"]
    /// An ID that today's hand library holds under another album.
    static let movedFakeSpot = ["resume.service": "Apple Music", "resume.list": "applemusic:album:sh2",
                                "resume.track": "applemusic:song:sh1", "resume.t": "42"]
    /// A run on the real library (a real playlist, and a library song with no list).
    static let realSpot = ["resume.service": "Apple Music", "resume.list": "p.XyZ123abc",
                           "resume.track": "i.AbC987", "resume.t": "75"]
    static let realSongAlone = ["resume.service": "Apple Music", "resume.list": "",
                                "resume.track": "1440833098", "resume.t": "0"]
    static let goodSpot = ["resume.service": "Apple Music", "resume.list": "applemusic:album:sh1",
                           "resume.track": "applemusic:song:sh4", "resume.t": "30"]
    static let offline = ["settings.offlineMode": "true"]
    static let looks = ["settings.service": "Spotify", "settings.deviceColor": "Pink", "settings.wheelColor": "Silver",
                        "settings.coverFlow": "All", "settings.shuffle": "true", "settings.repeat": "All"]

    static func merged(_ parts: [String: String]...) -> [String: String] {
        parts.reduce(into: [:]) { all, part in all.merge(part) { _, new in new } }
    }

    static let cases: [Saved] = [
        Saved(name: "nothing saved (a new install)", values: [:]),
        Saved(name: "setup done", values: setUp),
        Saved(name: "setup done, no network path yet", values: setUp, path: nil),
        Saved(name: "setup done, no network", values: setUp, path: false),
        Saved(name: "spot from the 80-album fake run", values: merged(setUp, oldFakeSpot)),
        Saved(name: "spot whose song moved album", values: merged(setUp, movedFakeSpot)),
        Saved(name: "spot from a real library run", values: merged(setUp, realSpot)),
        Saved(name: "real library song with no list", values: merged(setUp, realSongAlone)),
        Saved(name: "spot in today's fake library", values: merged(setUp, goodSpot)),
        Saved(name: "Offline Mode on", values: merged(setUp, offline)),
        Saved(name: "Offline Mode on, no network", values: merged(setUp, offline), path: false),
        Saved(name: "saved service, color and play settings", values: merged(setUp, looks)),
        Saved(name: "everything, old fake spot", values: merged(setUp, oldFakeSpot, offline, looks)),
        Saved(name: "everything, real spot, no network", values: merged(setUp, realSpot, offline, looks), path: false),
        Saved(name: "spot and color with setup not done", values: merged(oldFakeSpot, looks)),
    ]

    /// The phone's store in hand mode, started as `PhoneModel.init` and `startDevice` do.
    @MainActor final class Phone {
        let clock = Clock()
        let store: Store
        var faults: [String] = []
        var cpu = 0.0, sends = 0

        init(_ saved: Saved) {
            let settings = FakeSettings()
            settings.values = saved.values
            let clock = self.clock
            var env = Dependencies(now: { clock.now }, random: { _ in 0 })
            env.sleep = { clock.wait($0) }
            store = Store(player: FakePlayer(), library: HandLibrary(), env: env, settings: settings, platform: .phone)
            store.send(.launch)
            store.send(.arrived)
            if let path = saved.path { store.send(.networkPath(satisfied: path)) }
        }

        /// `seconds` of app time in 0.1 s ticks; the library's answers land between them.
        func run(_ seconds: Double = 15, _ step: String) async {
            for _ in 0..<Int(seconds * 10) {
                let c0 = threadCPU()
                clock.wait(0.1)
                store.send(.tick)
                cpu += threadCPU() - c0; sends += 1
                for _ in 0..<4 { await Task.yield() }
                let c1 = threadCPU()
                look(step)
                cpu += threadCPU() - c1
            }
        }

        func send(_ action: Action, _ step: String) async {
            clock.wait(0.5)
            let c0 = threadCPU()
            store.send(action)
            look(step)
            cpu += threadCPU() - c0; sends += 1
            await run(3, step)
        }

        /// Any Can't Reach look now.
        func look(_ step: String) {
            let s = store.state
            for (i, f) in s.stack.enumerated() where f.error { note("\(step): frame \(i) \(f.screen) shows the error look") }
            if s.toast.contains("Can’t reach") { note("\(step): toast \"\(s.toast)\"") }
            if s.innerLook == .cantReach { note("\(step): innerLook .cantReach") }
            if s.innerPage == .cantReach { note("\(step): innerPage .cantReach") }
        }

        func note(_ fault: String) { if !faults.contains(fault) { faults.append(fault) } }
    }

    @MainActor @Test(arguments: cases) func handModeNeverShowsCantReachOnSavedState(_ saved: Saved) async {
        let p = Phone(saved)
        defer { print("CPU-DIAG hand mode \(saved.name): main-thread cpu \(String(format: "%.2f", p.cpu)) s in \(p.sends) sends") }
        await p.run(15, "launch")
        let setupDone = saved.values["setup.done"] == "true"
        if !setupDone {
            #expect(p.store.state.stack.first?.screen == .hello, "\(saved.name): first screen \(p.store.state.stack.map(\.screen))")
            #expect(p.faults.isEmpty, "\(saved.name): \(p.faults)")
            return
        }
        // The first screen: the main menu, signed in, every fake album known.
        var s = p.store.state
        #expect(s.stack.map(\.screen) == [.main] && s.signedIn && !s.restoring, "\(saved.name): \(s.stack.map(\.screen)) signedIn \(s.signedIn)")
        #expect(s.service == .appleMusic)
        #expect(s.coverFlowAlbums.count >= 3, "\(saved.name): \(s.coverFlowAlbums.count) albums on the first screen")
        // The restored song: the saved one when today's library has it there, else none.
        let spotHere = HandLibrary.contextSongs(saved.values["resume.list"] ?? "-").contains { $0.id == saved.values["resume.track"] }
        let shown = s.current.map { $0.track == saved.values["resume.track"] } ?? false
        #expect(shown == (spotHere && saved.values["resume.list"] != nil), "\(saved.name): current \(String(describing: s.current))")

        // Each list row of the main menu opens, loads, and goes back.
        let rows = s.rows(for: s.top)
        for (index, row) in rows.enumerated() where [.coverFlow, .albums, .playlists, .artists, .songs, .likedSongs].contains(row) {
            for _ in 0..<20 where p.store.state.top.sel != index {
                await p.send(.wheel(p.store.state.top.sel < index ? 1 : -1), "to \(row)")
            }
            #expect(p.store.state.top.sel == index, "\(saved.name): the wheel did not reach \(row)")
            await p.send(.select, "open \(row)")
            await p.run(12, "in \(row)")
            s = p.store.state
            #expect(s.stack.count == 2 && !s.top.loading, "\(saved.name): \(row) still loading or not open: \(s.stack.map(\.screen))")
            await p.send(.menu, "back from \(row)")
        }

        // The open Duo: the album screen, an album opens with its songs.
        await p.send(.screenShape(.wide), "inner")
        await p.run(12, "inner")
        s = p.store.state
        #expect(s.innerLook == .albums, "\(saved.name): innerLook \(s.innerLook)")
        if s.innerLook == .albums, let middle = s.coverFlowAlbums.firstIndex(where: { $0.id == s.innerAlbum?.id }) {
            await p.send(.flowTap(index: middle), "inner open")
            await p.run(12, "inner open")
            #expect(p.store.state.inner.open && p.store.state.innerPage == .songs, "\(saved.name): page \(p.store.state.innerPage)")
            await p.send(.albumClose, "inner close")
        }
        await p.send(.screenShape(.tall), "folded")
        #expect(p.faults.isEmpty, "\(saved.name): \(p.faults)")
    }

    /// The gap of #1292 point 2: hand mode still runs the real `DownloadedRead`
    /// (PhoneModel.swift:306, :318, :534). With Offline Mode on (saved) or no network, its set
    /// filters the fake lists. The Simulator's real library has none of the fake songs, so an
    /// answer hides every fake album: the inner display shows No Downloaded Albums, not Can't
    /// Reach. This test pins today's store behavior for that answer; the fix is in `PhoneModel`.
    @MainActor @Test func aRealDownloadedSetHidesTheFakeAlbumsWhenOffline() async {
        let p = Phone(Saved(name: "Offline Mode on", values: Self.merged(Self.setUp, Self.offline)))
        await p.run(15, "launch")
        #expect(p.store.state.coverFlowAlbums.count >= 3)  // no set yet: no filter
        await p.send(.downloadedRead(DownloadedSet(songs: ["i.RealSimulatorSong"])), "real set")
        await p.send(.screenShape(.wide), "inner")
        await p.run(12, "inner")
        #expect(p.store.state.coverFlowAlbums.isEmpty)
        #expect(p.store.state.innerLook == .noDownloads)
        #expect(p.faults.isEmpty, "\(p.faults)")
    }
}
