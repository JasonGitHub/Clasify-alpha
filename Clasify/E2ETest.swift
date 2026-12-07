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
    /// The "Open myPod" key that the fake server takes: 43 base64url characters.
    static let key = "E2E-test-key-" + String(repeating: "a", count: 30)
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
    /// What Get New Version would open.
    private var updateTarget: URL?

    init(store: Store) { self.store = store }

    /// Takes over the browser pages, then runs the phase's steps.
    static func start(store: Store, link: BetaDownloadLink) -> E2ETest {
        let test = E2ETest(store: store)
        store.onOpenActivatePage = { [weak test] page in
            E2EConfig.log("open page \(page)")
            test?.opened = page
        }
        store.onGetNewBeta = { [weak test] in
            E2EConfig.log("open update \(link.target.absoluteString)")
            test?.updateTarget = link.target
        }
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

    /// Settings Sign in, the free songs, the pay screen, Join, Cancel, and (fake server) "It's\n    /// yours.", Sign out and Sign in, and the Open myPod link.
    private func pay() async {
        guard await until("main menu", seconds: 20, { $0.top.screen == .main }) else { return }
        check("a launch build that is not joined", s.beta?.launch == true && !s.activated)
        check("no free song yet", s.freeSongs.isEmpty)
        await shot("main")
        // Settings: Sign in, while this Mac is not joined.
        guard await openSettings(), await expectRow(.signIn, "Settings has Sign in") else { return }
        await shot("settings-sign-in")
        guard await back(to: .main) else { return }
        guard await pick(.songs, "the Songs list") else { return }
        guard await until("the songs", seconds: 10, { $0.rows(for: $0.top).contains(.track(E2ELibrary.songs[0].id)) }) else { return }
        await shot("songs")
        for n in 0..<freeSongLimit {
            guard await pick(.track(E2ELibrary.songs[n].id), "song \(n + 1)") else { return }
            guard await until("song \(n + 1) counts", seconds: 10, { $0.freeSongs.count == n + 1 }) else { return }
            check("song \(n + 1) plays", s.isPlaying && s.top.screen != .pay)
            await shot("free-song-\(n + 1)")
            store.send(.menu)  // back to the list
            guard await until("the list again", seconds: 5, { $0.rows(for: $0.top).contains(.track(E2ELibrary.songs[0].id)) }) else { return }
        }
        let fourth = E2ELibrary.songs[freeSongLimit].id
        guard await pick(.track(fourth), "song 4") else { return }
        guard await until("the pay screen", seconds: 10, { $0.top.screen == .pay && $0.payStep == .join }) else { return }
        check("playback stopped", !s.isPlaying)
        await shot("pay")
        // Join myPod: the server's one-time code, on the join page.
        opened = nil
        store.send(.select)
        guard await until("the wait for the browser", seconds: 10, { $0.payStep == .waiting }) else { return }
        guard await until("the join page", seconds: 15, { _ in self.opened != nil }) else { return }
        let page = URLComponents(string: opened ?? "")
        check("join page is getmypod.app/join/ with a code (\(opened ?? "-"))",
              page?.host == "getmypod.app" && page?.path == "/join/" && page?.queryItems?.first { $0.name == "d" }?.value?.isEmpty == false)
        check("the pay screen's door has no Sign in step", page?.queryItems?.contains { $0.name == "signin" } == false)
        await shot("waiting")
        store.send(.menu)  // Cancel
        guard await until("Join myPod again after Cancel", seconds: 10, { $0.top.screen == .pay && $0.payStep == .join }) else { return }
        await shot("cancelled")
        check("the server answers (not offline)", s.activation != .offline)
        guard E2EConfig.paid else { return E2EConfig.log("paid steps skipped: this server cannot pay") }
        // The fake server makes this Mac paid a few seconds after the second join.
        opened = nil
        store.send(.select)
        guard await until("the second wait", seconds: 10, { $0.payStep == .waiting }) else { return }
        guard await until("It's yours.", seconds: 30, { $0.payStep == .joined }) else { return }
        check("joined", s.activated)
        await shot("its-yours", wait: 0.4)
        guard await until("song 4 plays again", seconds: 15, { $0.top.screen != .pay && $0.isPlaying && $0.current?.track == fourth }) else { return }
        await shot("plays-again")
        await signInAndOut()
    }

    /// Settings Sign out and Sign in, then the "Open myPod" link (fake server only).
    private func signInAndOut() async {
        // Sign out, with its confirm: out of myPod and of the music.
        guard await openSettings(), await expectRow(.signOut, "Settings has Sign out once joined") else { return }
        await shot("settings-sign-out")
        guard await signOut() else { return }
        // Sign in from Settings: the join page, the wait, "It's yours.", back to Settings.
        guard await reachMain(), await openSettings(), await expectRow(.signIn, "Settings has Sign in after Sign out") else { return }
        opened = nil
        guard await pick(.signIn, "Sign in") else { return }
        guard await until("Sign in waits for the browser", seconds: 10, { $0.top.screen == .pay && $0.payStep == .waiting }) else { return }
        guard await until("Sign in opens the join page", seconds: 15, { _ in self.opened?.hasPrefix("https://getmypod.app/join/?d=") == true }) else { return }
        check("the Sign in door opens the Sign in step", URLComponents(string: opened ?? "")?.queryItems?.contains { $0.name == "signin" && $0.value == "1" } == true)
        await shot("sign-in-waiting")
        guard await until("It's yours. after Sign in", seconds: 30, { $0.payStep == .joined }) else { return }
        await shot("sign-in-its-yours", wait: 0.4)
        guard await until("back on Settings with Sign out", seconds: 10, { $0.top.screen == .settings && $0.rows(for: $0.top).contains(.signOut) }) else { return }
        await shot("settings-joined-again")
        // Sign out again; the next song start shows the pay screen: the free count is full.
        guard await signOut(), await reachMain() else { return }
        guard await pick(.songs, "the Songs list") else { return }
        guard await until("the songs", seconds: 10, { $0.rows(for: $0.top).contains(.track(E2ELibrary.songs[0].id)) }) else { return }
        guard await pick(.track(E2ELibrary.songs[0].id), "song 1 after Sign out") else { return }
        guard await until("the pay screen after Sign out", seconds: 10, { $0.top.screen == .pay && $0.payStep == .join }) else { return }
        check("the free count is full", s.freeSongs.count >= freeSongLimit && !s.isPlaying)
        await shot("pay-after-sign-out")
        // A link in another form does nothing.
        NSWorkspace.shared.open(URL(string: "mypod://open?k=tooShort")!)
        try? await Task.sleep(for: .seconds(4))
        check("a bad link does nothing", !s.activated && s.top.screen == .pay && s.payStep == .join)
        await shot("bad-link")
        // The "Open myPod" link: the fake server takes this key and joins this Mac.
        NSWorkspace.shared.open(URL(string: "mypod://open?k=\(E2EConfig.key)")!)
        guard await until("It's yours. from the Open myPod link", seconds: 20, { $0.payStep == .joined && $0.activated }) else { return }
        await shot("link-its-yours", wait: 0.4)
        guard await until("song 1 plays after the link", seconds: 15, { $0.top.screen != .pay && $0.isPlaying && $0.current?.track == E2ELibrary.songs[0].id }) else { return }
        await shot("link-plays")
    }

    /// Sign out and its confirm; waits until the server heard it.
    private func signOut() async -> Bool {
        if s.top.screen != .settings { guard await openSettings() else { return false } }
        guard await pick(.signOut, "Sign out") else { return false }
        guard await until("the confirm", seconds: 5, { $0.top.screen == .confirm }) else { return false }
        await shot("sign-out-confirm")
        guard await pick(.confirmSignOut, "confirm Sign out") else { return false }
        guard await until("signed out, and the server heard it", seconds: 15, { !$0.activated && !$0.signOutPending && !$0.signOutInFlight }) else { return false }
        check("the free count is full after Sign out", s.freeSongs.count >= freeSongLimit)
        await shot("signed-out")
        return true
    }

    /// A newer build in the launch feed: the update notice.
    private func update() async {
        guard await until("the update notice", seconds: 30, { $0.top.screen == .betaNew }) else { return }
        await shot("update-notice")
        store.send(.select)  // Get New Version
        guard await until("Get New Version opens something", seconds: 5, { _ in self.updateTarget != nil }) else { return }
        let dmg = updateTarget
        check("Get New Version opens the feed's DMG (\(dmg?.absoluteString ?? "-"))",
              dmg?.host() == "dl.getmypod.app" && dmg?.path().hasPrefix("/launch/myPod-") == true && dmg?.pathExtension == "dmg")
        await shot("after-get")
    }

    // MARK: Helpers

    /// MENU until `screen` shows.
    private func back(to screen: Screen) async -> Bool {
        for _ in 0..<8 where s.top.screen != screen {
            store.send(.menu)
            try? await Task.sleep(for: .milliseconds(700))
        }
        return await until("back to \(screen)", seconds: 3, { $0.top.screen == screen })
    }

    /// Settings, from the main menu.
    private func openSettings() async -> Bool {
        guard await back(to: .main), await pick(.settings, "Settings") else { return false }
        return await until("Settings", seconds: 5, { $0.top.screen == .settings })
    }

    /// The row is there; it shows selected, for the capture.
    private func expectRow(_ row: Row, _ what: String) async -> Bool {
        guard await until(what, seconds: 5, { $0.rows(for: $0.top).contains(row) }) else { return false }
        return await move(to: row, what)
    }

    /// After a sign-out: picks On This Mac again (the fake library) and passes the setup
    /// screens until the main menu shows.
    private func reachMain() async -> Bool {
        for _ in 0..<30 {
            switch s.top.screen {
            case .main: E2EConfig.log("ok main menu again"); return true
            case .pickMusic: _ = await pick(.pickService(.local), "On This Mac")
            case .settings, .confirm, .pay, .now, .tracks: store.send(.menu)
            default: E2EConfig.log("on \(s.top.screen): center"); store.send(.select)
            }
            try? await Task.sleep(for: .seconds(1))
        }
        return await until("main menu again", seconds: 1, { $0.top.screen == .main })
    }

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
        await shot("fail")
        return false
    }

    /// Turns the wheel to `row` one step at a time, then presses the center.
    private func pick(_ row: Row, _ what: String) async -> Bool {
        guard await move(to: row, what) else { return false }
        E2EConfig.log("pick \(what)")
        store.send(.select)
        try? await Task.sleep(for: .milliseconds(800))
        return true
    }

    /// Turns the wheel to `row` one step at a time, so it shows selected.
    private func move(to row: Row, _ what: String) async -> Bool {
        for _ in 0..<40 {
            let rows = s.rows(for: s.top)
            guard let target = rows.firstIndex(of: row) else { break }
            if s.top.sel == target { return true }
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
