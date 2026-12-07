#if E2E
import AppKit
import ClasifyCore
import Foundation

/// The paid-flow end-to-end test (CTO 12-07, Jason: "live e2e and integration testing before
/// handing anything to me"). Only the e2e test build has this code: `.github/workflows/app-e2e.yml`
/// builds with the Swift condition `E2E`, and no other workflow sets it (app-launch.yml checks
/// that a real build has no `E2ETest-paid-flow` text in its binary).
///
/// In the e2e build the app is a launch build with a fake library of 5 songs and a silent fake
/// player (no Spotify or Apple Music login). The server host and the launch feed come from the
/// launch arguments `-e2e.host` and `-e2e.feed`. Pages that would open in the browser are only
/// written to stdout. `-e2e.phase pay` plays 3 free songs, picks a fourth (the pay screen), joins
/// and cancels, then, with `-e2e.paid yes` (the fake server makes the Mac paid at the second
/// join), waits for "It's yours." and the song that plays again. `-e2e.phase update` waits for the
/// update notice. Each step writes `E2ETest-paid-flow SHOT <name> <window>`, then waits, so the
/// workflow can capture the window; the run ends with `E2ETest-paid-flow RESULT pass|fail`.
enum E2EConfig {
    private static var args: UserDefaults { .standard }  // launch arguments are its argument domain
    static var host: URL { args.string(forKey: "e2e.host").flatMap(URL.init(string:)) ?? URL(string: "http://127.0.0.1:8787")! }
    static var feed: URL { args.string(forKey: "e2e.feed").flatMap(URL.init(string:)) ?? host.appending(path: "launch/latest.json") }
    static var phase: String { args.string(forKey: "e2e.phase") ?? "pay" }
    static var paid: Bool { args.string(forKey: "e2e.paid") == "yes" }
    /// A launch build, as the signed one: it has no Developer ID signature to read.
    static var beta: BetaBuild {
        let number = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String).flatMap { Int($0) } ?? 0
        return BetaBuild(signed: Date().timeIntervalSinceReferenceDate, number: number, launch: true)
    }

    static func log(_ line: String) {
        FileHandle.standardOutput.write(Data("E2ETest-paid-flow \(line)\n".utf8))
    }
}

/// Five songs in one list, in memory.
@MainActor final class E2ELibrary: Library {
    static let songs = (1...5).map { Track(id: "e2e:song:\($0)", title: "Test Song \($0)", artist: "myPod Test", duration: 200) }
    static let list = Playlist(id: "e2e:list", name: "Test Songs", tracks: [], trackCount: songs.count)
    let words = LibraryWords.local
    var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)?

    func playlists() async -> [Playlist]? { [Self.list] }
    func tracks(of playlist: String) async -> [Track]? {
        onProgress?(playlist, Self.songs.count, Self.songs.count, 0)
        return Self.songs
    }
    func rereadPlaylists() async -> [Playlist]? { await playlists() }
    func reread(_ playlist: String) async -> [Track]? { await tracks(of: playlist) }
    func track(_ id: String) async -> Track? { Self.songs.first { $0.id == id } }
    func prefetch() async -> LibraryCount { LibraryCount(playlists: [Self.list], songs: Self.songs) }
    func logIn(page: String?) async -> LoginResult { .ok }
    func cancelLogIn() async {}
    func restoreSession() async -> LoginResult { .ok }
    func logOut() {}
}

/// Plays nothing. A song it loads reports a start, then a time past `freeSongSeconds`, so it
/// counts as a free song within about 1 s.
@MainActor final class E2EPlayer: Player {
    var send: ((Action) -> Void)?
    private var playing: String?

    func load(trackID: String, context: String?, autoplay: Bool, generation: Int) {
        E2EConfig.log("player load \(trackID) autoplay=\(autoplay)")
        playing = trackID
        guard autoplay else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            self?.send?(.position(1, generation: generation))
            try? await Task.sleep(for: .milliseconds(700))
            self?.send?(.position(freeSongSeconds + 1, generation: generation))
        }
    }
    func pause() { E2EConfig.log("player pause") }
    func resume() { E2EConfig.log("player resume") }
    func stop() { E2EConfig.log("player stop") }
    func next(generation: Int) {
        let ids = E2ELibrary.songs.map(\.id)
        let at = playing.flatMap { ids.firstIndex(of: $0) } ?? -1
        playing = ids[(at + 1) % ids.count]
        if let id = playing { send?(.trackChanged(id, playing: true, generation: generation)) }
    }
    func prev(generation: Int) {}
    func setShuffle(_ on: Bool) {}
    func setRepeat(_ mode: RepeatMode) {}
    func seek(to seconds: Double, generation: Int) {}
    func setVolume(_ percent: Int) {}
}

/// The steps. Each one checks the state and saves a window capture (by the workflow).
@MainActor final class E2ETest {
    private let store: Store
    private var failures: [String] = []
    private var shots = 0
    /// The newest page the app would open in the browser.
    private var opened: String?

    init(store: Store) { self.store = store }

    /// Takes over the browser pages, then runs the phase's steps.
    static func start(store: Store, link: BetaDownloadLink) -> E2ETest {
        let test = E2ETest(store: store)
        store.onOpenActivatePage = { [weak test] page in
            E2EConfig.log("open page \(page)")
            test?.opened = page
        }
        store.onGetNewBeta = { E2EConfig.log("open update \(link.target.absoluteString)") }
        E2EConfig.log("start phase=\(E2EConfig.phase) server=\(E2EConfig.host.host() == "127.0.0.1" ? "fake" : "test") paid=\(E2EConfig.paid)")
        Task { @MainActor in
            await test.run()
            E2EConfig.log("RESULT \(test.failures.isEmpty ? "pass" : "fail") \(test.failures.joined(separator: "; "))")
            try? await Task.sleep(for: .seconds(2))
            exit(test.failures.isEmpty ? 0 : 1)
        }
        return test
    }

    private var s: AppState { store.state }

    private func run() async {
        switch E2EConfig.phase {
        case "update": await update()
        default: await pay()
        }
    }

    /// The free songs, the pay screen, Join, Cancel, and (fake server) "It's yours.".
    private func pay() async {
        guard await until("main menu", seconds: 20, { $0.top.screen == .main }) else { return }
        check("a launch build that is not joined", s.launchBuild && !s.activated)
        check("no free song yet", s.freeSongs.isEmpty)
        await shot("01-main")
        guard await pick(.songs, "the Songs list") else { return }
        guard await until("the songs", seconds: 10, { $0.rows(for: $0.top).contains(.track(E2ELibrary.songs[0].id)) }) else { return }
        await shot("02-songs")
        for n in 0..<freeSongLimit {
            guard await pick(.track(E2ELibrary.songs[n].id), "song \(n + 1)") else { return }
            guard await until("song \(n + 1) counts", seconds: 10, { $0.freeSongs.count == n + 1 }) else { return }
            check("song \(n + 1) plays", s.isPlaying && s.top.screen != .pay)
            await shot("03-free-song-\(n + 1)")
            store.send(.menu)  // back to the list
            guard await until("the list again", seconds: 5, { $0.rows(for: $0.top).contains(.track(E2ELibrary.songs[0].id)) }) else { return }
        }
        let fourth = E2ELibrary.songs[freeSongLimit].id
        guard await pick(.track(fourth), "song 4") else { return }
        guard await until("the pay screen", seconds: 10, { $0.top.screen == .pay && $0.payStep == .join }) else { return }
        check("playback stopped", !s.isPlaying)
        await shot("04-pay")
        // Join myPod: the server's one-time code, on the join page.
        opened = nil
        store.send(.select)
        guard await until("the wait for the browser", seconds: 10, { $0.payStep == .waiting }) else { return }
        guard await until("the join page", seconds: 15, { _ in self.opened != nil }) else { return }
        let page = URLComponents(string: opened ?? "")
        check("join page is getmypod.app/join/ with a code (\(opened ?? "-"))",
              page?.host == "getmypod.app" && page?.path == "/join/" && page?.queryItems?.first { $0.name == "d" }?.value?.isEmpty == false)
        await shot("05-waiting")
        store.send(.menu)  // Cancel
        guard await until("Join myPod again after Cancel", seconds: 10, { $0.top.screen == .pay && $0.payStep == .join }) else { return }
        await shot("06-cancelled")
        check("the server answers (not offline)", s.activation != .offline)
        guard E2EConfig.paid else { return E2EConfig.log("paid steps skipped: this server cannot pay") }
        // The fake server makes this Mac paid a few seconds after the second join.
        opened = nil
        store.send(.select)
        guard await until("the second wait", seconds: 10, { $0.payStep == .waiting }) else { return }
        guard await until("It's yours.", seconds: 30, { $0.payStep == .joined }) else { return }
        check("joined", s.activated)
        await shot("07-its-yours", wait: 0.4)
        guard await until("song 4 plays again", seconds: 15, { $0.top.screen != .pay && $0.isPlaying && $0.current?.track == fourth }) else { return }
        await shot("08-plays-again")
        check("no free count once joined", !s.freeCounts)
    }

    /// A newer build in the launch feed: the update notice.
    private func update() async {
        guard await until("the update notice", seconds: 30, { $0.top.screen == .betaNew }) else { return }
        await shot("01-update-notice")
        store.send(.select)  // Get New Version
        try? await Task.sleep(for: .seconds(1))
        await shot("02-after-get")
    }

    // MARK: Helpers

    private func check(_ what: String, _ ok: Bool) {
        E2EConfig.log("\(ok ? "ok" : "FAIL") \(what)")
        if !ok { failures.append(what) }
    }

    /// Waits until `ok`, polling the state; a fail when it does not come in time.
    private func until(_ what: String, seconds: Double, _ ok: (AppState) -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if ok(s) { E2EConfig.log("ok \(what)"); return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        check("\(what) (screen \(s.top.screen), pay \(s.payStep))", false)
        await shot("fail-\(failures.count)")
        return false
    }

    /// Turns the wheel to `row` one step at a time, then presses the center.
    private func pick(_ row: Row, _ what: String) async -> Bool {
        for _ in 0..<40 {
            let rows = s.rows(for: s.top)
            guard let target = rows.firstIndex(of: row) else { break }
            if s.top.sel == target {
                E2EConfig.log("pick \(what)")
                store.send(.select)
                try? await Task.sleep(for: .milliseconds(800))
                return true
            }
            store.send(.wheel(target > s.top.sel ? 1 : -1))
            try? await Task.sleep(for: .milliseconds(250))
        }
        check("\(what): no row on \(s.top.screen)", false)
        return false
    }

    /// Asks the workflow to capture myPod's window, and gives it time.
    private func shot(_ name: String, wait: Double = 1.5) async {
        try? await Task.sleep(for: .milliseconds(500))  // the screen's change ends
        shots += 1
        let window = NSApp.windows.filter(\.isVisible).max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        E2EConfig.log("SHOT \(String(format: "%02d", shots))-\(name) \(window?.windowNumber ?? 0) screen=\(s.top.screen)")
        try? await Task.sleep(for: .seconds(wait))
    }
}
#endif
