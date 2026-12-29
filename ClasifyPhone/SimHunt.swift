#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import ClasifyShell
import Foundation
import UIKit

/// TEST ONLY, never merged: a walk that is filmed (label "simwalk-film") to hunt for faults that show
/// for some frames only. Made-up names and drawn covers. A label over the device names each part in
/// the film; the lines "hunt at …" give the same names with the film's time.
@MainActor enum SimHunt {
    static let on = SimWalk.on && CommandLine.arguments.contains("-SimWalkFilm")
    /// Which film this run makes.
    static let part = 4
}

/// A library whose size, speed and answers the walk sets.
@MainActor final class SimHuntLibrary: Library {
    static var songs: [Track] = make(albums: 1_000)
    static var lists: [Playlist] = names(12)
    static var login = LoginResult.ok
    static var fails = false
    static var wait = 150

    private static let first = ["Amber", "Blue", "Copper", "Distant", "Ember", "Faded", "Garden", "Harbor", "Ivory", "Juniper", "Kites", "Lost", "Marble",
                                "Night", "Open", "Paper", "Quiet", "River", "Slow", "Tidal", "Under", "Velvet", "Winter", "Xenon", "Yellow", "Zinc"]
    private static let second = ["Avenue", "Bridges", "Clouds", "Days", "Echoes", "Ferry", "Hours", "Lights", "Rooms", "Weather"]
    private static let third = ["", " at Dawn", " and the Long Way Home Again", " II", " in Blue"]

    static func word(_ n: Int) -> String {
        "\(first[n % 26]) \(second[(n / 26) % 10])\(third[(n / 260) % 5])"
    }
    static func artist(_ n: Int) -> String { "\(second[(n / 26) % 10]) \(first[(n * 7) % 26])" }
    static func names(_ count: Int) -> [Playlist] {
        (0..<count).map { Playlist(id: "applemusic:playlist:sh\($0)", name: word($0 * 27), tracks: [], trackCount: 40) }
    }
    static func make(albums: Int, perAlbum: Int = 10) -> [Track] {
        (0..<albums).flatMap { a in
            let album = Album(id: "applemusic:album:sh\(a)", name: word(a), artist: artist(a % 260))
            return (0..<perAlbum).map { n in
                Track(id: "applemusic:song:sh\(a * perAlbum + n)", title: word(a * 3 + n * 11), artist: artist(a % 260), duration: 200,
                      coverID: SimWalk.cover(a, 300), album: album, disc: 1, number: n + 1, largeCoverID: SimWalk.cover(a, 1200))
            }
        }
    }

    let words = LibraryWords.appleMusic
    var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)?

    private func read() async { try? await Task.sleep(for: .milliseconds(Self.wait)) }
    func playlists() async -> [Playlist]? { await read(); return Self.fails ? nil : Self.lists }
    func rereadPlaylists() async -> [Playlist]? { await playlists() }
    func reread(_ playlist: String) async -> [Track]? { await tracks(of: playlist) }
    func track(_ id: String) async -> Track? { Self.songs.first { $0.id == id } }
    func prefetch() async -> LibraryCount { LibraryCount(playlists: Self.lists, songs: Self.songs) }
    func logIn(page: String?) async -> LoginResult { Self.login }
    func cancelLogIn() async {}
    func restoreSession() async -> LoginResult { Self.login }
    func logOut() {}
    func artists() async -> [Playlist]? {
        await read()
        guard !Self.fails else { return nil }
        return Set(Self.songs.map(\.artist)).sorted().map { Playlist(id: "applemusic:artist:" + $0, name: $0, tracks: [], trackCount: 0) }
    }
    func tracks(of playlist: String) async -> [Track]? {
        await read()
        guard !Self.fails else { return nil }
        let all = Self.songs
        let songs: [Track]
        if Album.isID(playlist) {
            songs = Album.songs(playlist, in: all)
        } else if Playlist.isArtistID(playlist) {
            let name = String(playlist.dropFirst("applemusic:artist:".count))
            songs = all.filter { $0.artist == name }
        } else if playlist.hasPrefix("applemusic:playlist:sh"), let p = Int(playlist.dropFirst("applemusic:playlist:sh".count)) {
            songs = all.isEmpty ? [] : (0..<40).map { all[(p * 37 + $0 * 7) % all.count] }
        } else {
            songs = Track.titleOrder(all)
        }
        onProgress?(playlist, songs.count, songs.count, Set(songs.compactMap(\.album)).count)
        return songs
    }
}

@MainActor final class SimHuntRun {
    private let run: SimWalkRun
    private let finger: @MainActor (Action) -> Void
    private var s: AppState { run.s }
    private var filmStart = Date()
    private var label: UILabel?
    private var window: UIWindow?
    private var count = 0

    private init(store: Store, finger: @escaping @MainActor (Action) -> Void) {
        run = SimWalkRun(store: store, finger: finger)
        self.finger = finger
    }

    static func start(store: Store, finger: @escaping @MainActor (Action) -> Void) {
        let hunt = SimHuntRun(store: store, finger: finger)
        Task { @MainActor in
            await hunt.walk()
            PlayLog.shared.add("simwalk done")
            try? await Task.sleep(for: .seconds(1))
            exit(0)
        }
    }

    // MARK: Tools

    private func wait(_ t: Double) async { await run.wait(t) }

    /// Names the next part in the film and in the log.
    private func mark(_ name: String) {
        count += 1
        label?.text = "\(count) \(name)"
        PlayLog.shared.add("hunt at \(String(format: "%.2f", Date().timeIntervalSince(filmStart))) #\(count) \(name) | \(s.top.screen) sel \(s.top.sel)")
    }

    private func showLabel() {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .alert
        w.isUserInteractionEnabled = false
        w.backgroundColor = .clear
        let view = UIViewController()
        view.view.backgroundColor = .clear
        let l = UILabel(frame: CGRect(x: 20, y: 72, width: scene.screen.bounds.width - 40, height: 24))
        l.textColor = .yellow
        l.font = .monospacedSystemFont(ofSize: 14, weight: .bold)
        view.view.addSubview(l)
        w.rootViewController = view
        w.isHidden = false
        (label, window) = (l, w)
    }

    private func look(dark: Bool) {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for w in scene.windows where w !== window { w.overrideUserInterfaceStyle = dark ? .dark : .light }
        }
    }

    private func film(_ word: String) async -> Bool {
        let done = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("simwalk-film-\(word)")
        try? FileManager.default.removeItem(at: done)
        PlayLog.shared.add("simwalk film: \(word)")
        return await run.until(30) { FileManager.default.fileExists(atPath: done.path) }
    }

    /// The thumb turns `steps` wheel steps of 24 degrees, one each `gap` seconds: Cover Flow gets the angle
    /// (6 parts a step), the lists get steps, as `ClickWheel` sends them.
    private func turn(_ steps: Int, _ gap: Double, lift: Bool = true) async {
        let sign = steps < 0 ? -1.0 : 1.0
        var angle = 0.0, followed = false
        for _ in 0..<abs(steps) {
            if s.wheelFollows {
                for _ in 0..<4 {
                    angle += sign * 6
                    if s.lettersFollowThumb { finger(.wheelThumb(.moved)) }
                    finger(.wheelFollow(turned: angle))
                    followed = true
                    await wait(gap / 4)
                }
            } else {
                if s.lettersFollowThumb { finger(.wheelThumb(.moved)) }
                finger(.wheel(Int(sign)))
                await wait(gap)
            }
        }
        guard lift else { return }
        if followed { finger(.wheelFollowEnd) }
        if s.lettersFollowThumb { finger(.wheelThumb(.lifted)) }
    }

    private func press(_ action: Action, _ then: Double) async { finger(action); await wait(then) }

    /// `steps` wheel steps with `each` of them in one go, as when the phone drops frames in a hard spin.
    private func burst(_ steps: Int, each: Int) async {
        for n in 0..<abs(steps) {
            if s.lettersFollowThumb { finger(.wheelThumb(.moved)) }
            finger(.wheel(steps.signum()))
            if n % each == each - 1 { await wait(0.016) }
        }
        if s.lettersFollowThumb { finger(.wheelThumb(.lifted)) }
    }

    /// Row `row` of the main menu under the selection, in one jump of quick steps.
    private func row(_ row: Row) async {
        guard let i = s.rows(for: s.top).firstIndex(of: row) else { return mark("NO ROW \(row)") }
        for _ in 0..<40 where s.top.sel != i { finger(.wheel(s.top.sel < i ? 1 : -1)); await wait(0.12) }
    }

    private func home() async {
        for _ in 0..<8 where s.top.screen != .main { await press(.menu, 0.7) }
        await wait(0.4)
    }

    private func newLibrary(_ songs: [Track], lists: Int = 12, login: LoginResult = .ok, fails: Bool = false, slow: Int = 150) async {
        (SimHuntLibrary.songs, SimHuntLibrary.lists) = (songs, SimHuntLibrary.names(lists))
        (SimHuntLibrary.login, SimHuntLibrary.fails, SimHuntLibrary.wait) = (login, fails, slow)
        finger(.accountChanged)
    }

    // MARK: The walk

    private func walk() async {
        PlayLog.shared.add("simwalk start")
        PlayLog.shared.add("hunt Reduce Motion \(UIAccessibility.isReduceMotionEnabled), frames \(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen.maximumFramesPerSecond })")
        for _ in 0..<30 {
            if s.top.screen == .main, s.stack.count == 1, s.playlistsLoaded { break }
            if s.top.screen != .main { finger(.select) }
            await wait(2)
        }
        run.step("main", s.top.screen == .main)
        showLabel()
        guard await film("start") else { return run.step("hunt film", false) }
        filmStart = Date()
        // Film 1 lost its first 12 s: the recording starts that late.
        for i in 1...13 { label?.text = "film starts \(i)"; await wait(1) }
        switch SimHunt.part {
        case 1: await lists()
        case 2: await moves()
        case 4: await cuts()
        default: await states()
        }
        mark("end")
        await wait(0.5)
        run.step("hunt film", await film("stop"))
    }

    /// Film 1: the main menu and turns in the long lists, both looks.
    private func lists() async {
        for dark in [true, false] {
            look(dark: dark)
            let look = dark ? "dark" : "light"
            await wait(0.5)
            mark("\(look) new account, main menu")
            await newLibrary(SimHuntLibrary.make(albums: 1_000))
            await wait(4)
            mark("\(look) main menu slow down"); await turn(8, 0.3)
            mark("\(look) main menu fast up"); await turn(-12, 0.03)
            await wait(0.8)
            for (name, target) in [("songs", Row.songs), ("albums", .albums), ("artists", .artists)] {
                await row(target)
                mark("\(look) \(name) open"); await press(.select, 1.2)
                mark("\(look) \(name) slow down"); await turn(8, 0.25)
                mark("\(look) \(name) fast down"); await turn(60, 0.03)
                mark("\(look) \(name) lift"); await wait(1)
                mark("\(look) \(name) fast up after a stop"); await turn(-30, 0.03, lift: false)
                mark("\(look) \(name) turn round in the spin"); await turn(20, 0.03, lift: false); await turn(-20, 0.03, lift: false); await turn(20, 0.03)
                await wait(0.8)
                mark("\(look) \(name) to the end"); await turn(160, 0.02)
                mark("\(look) \(name) at the end"); await turn(6, 0.1); await wait(0.8)
                mark("\(look) \(name) to the top"); await turn(-200, 0.02)
                mark("\(look) \(name) at the top"); await turn(-6, 0.1); await wait(0.8)
                mark("\(look) \(name) menu in a spin"); await turn(24, 0.03, lift: false); await press(.menu, 1)
                await home()
            }
        }
    }

    /// Film 2: the moves between the screens, with fast second presses, and Cover Flow.
    private func moves() async {
        await newLibrary(SimHuntLibrary.make(albums: 1_000))
        await wait(3)
        for dark in [true, false] {
            look(dark: dark)
            let look = dark ? "dark" : "light"
            await wait(0.6)
            await home()
            for (name, target) in [("cover flow", Row.coverFlow), ("playlists", .playlists), ("songs", .songs), ("settings", .settings)] {
                await row(target)
                mark("\(look) \(name) open and back"); await press(.select, 1.5); await press(.menu, 1.2)
                for gap in [0.08, 0.25] {
                    mark("\(look) \(name) back after \(gap)"); await press(.select, gap); await press(.menu, 1.1)
                    mark("\(look) \(name) twice after \(gap)"); await press(.select, 1.2); await press(.menu, gap); await press(.select, 1.1)
                    await home()
                }
            }
            await row(.coverFlow)
            await press(.select, 1.5)
            mark("\(look) flow slow"); await turn(6, 0.4); await wait(0.6)
            mark("\(look) flow fast"); await turn(50, 0.05); await wait(1)
            mark("\(look) flow letters back"); await turn(-60, 0.05); await wait(1)
            mark("\(look) flow panel open"); await press(.select, 1.2)
            mark("\(look) flow panel turn"); await turn(12, 0.08); await wait(0.4)
            mark("\(look) flow panel close and open"); await press(.menu, 0.15); await press(.select, 1.2)
            mark("\(look) flow song"); await press(.select, 1.6)
            mark("\(look) now next next prev"); await press(.next, 0.25); await press(.next, 0.25); await press(.prev, 1.2)
            mark("\(look) now volume"); await turn(6, 0.08); await wait(0.5); await turn(-6, 0.08); await wait(2.2)
            mark("\(look) now center presses"); for _ in 0..<4 { await press(.select, 0.6) }
            await wait(3)
            mark("\(look) now back"); await press(.menu, 0.2); await press(.menu, 0.2); await press(.menu, 1.2)
            await home()
            mark("\(look) fast in and out"); await row(.artists)
            for _ in 0..<3 { await press(.select, 0.12) }
            for _ in 0..<4 { await press(.menu, 0.12) }
            await wait(1.2)
            await home()
            mark("\(look) look change in a push"); await row(.playlists); await press(.select, 0.15); self.look(dark: !dark); await wait(1.2)
            self.look(dark: dark); await wait(0.8)
            await home()
        }
    }

    /// Film 4 (fault D): a second press during a slide, sent two ways: straight to the store from a task,
    /// as in films 1 to 3, and by a made finger, so the press reaches the store inside the touch event.
    private func cuts() async {
        await newLibrary(SimHuntLibrary.make(albums: 1_000))
        await wait(3)
        look(dark: false)
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows }).joined().first(where: { $0 !== self.window && !$0.isHidden }),
              let wheel = Self.wheel(in: window) else { return run.step("hunt wheel", false) }
        let box = wheel.convert(wheel.bounds, to: window)
        for (name, target) in [("playlists", Row.playlists), ("artists", .artists), ("songs", .songs)] {
            for gap in [0.1, 0.15, 0.25] {
                for touch in [false, true] {
                    let way = touch ? "touch" : "store"
                    func tap(_ action: Action, _ then: Double) async {
                        guard touch else { return await press(action, then) }
                        let y = action == .menu ? box.minY + box.height * 0.09 : box.midY
                        let made = WalkFinger(at: CGPoint(x: box.midX, y: y), in: window)
                        await wait(0.03)
                        made.lift()
                        if !made.missing.isEmpty { PlayLog.shared.add("hunt finger missing \(made.missing)") }
                        await wait(max(then - 0.03, 0.01))
                    }
                    await home()
                    await row(target)
                    mark("\(name) back \(gap) \(way)"); await tap(.select, gap); await tap(.menu, 1)
                    run.step("hunt \(name) back \(gap) \(way)", s.top.screen == .main)
                    mark("\(name) in \(gap) \(way)"); await tap(.select, 1.1); await tap(.menu, gap); await tap(.select, 1)
                    run.step("hunt \(name) in \(gap) \(way)", s.top.screen != .main)
                }
            }
        }
    }

    private static func wheel(in view: UIView) -> UIView? {
        if String(describing: type(of: view)) == "TouchCatcherView" { return view }
        return view.subviews.lazy.compactMap { wheel(in: $0) }.first
    }

    /// Film 3: the rare states: no songs, one song, slow reads, failed reads, offline, no access.
    private func states() async {
        for dark in [true, false] {
            look(dark: dark)
            let look = dark ? "dark" : "light"
            await wait(0.5)
            for (name, songs, lists) in [("no songs", [Track](), 0), ("one song", SimHuntLibrary.make(albums: 1, perAlbum: 1), 1), ("small", SimHuntLibrary.make(albums: 3), 2)] {
                mark("\(look) \(name) account"); await newLibrary(songs, lists: lists); await wait(2.5)
                for target in name == "small" || !dark ? [Row.coverFlow, .songs] : [Row.coverFlow, .playlists, .artists, .albums, .songs] {
                    await row(target)
                    mark("\(look) \(name) \(target)"); await press(.select, 1.2); await turn(4, 0.06); await wait(0.3); await turn(-4, 0.06)
                    await press(.select, 1); await home()
                }
                mark("\(look) \(name) shuffle songs"); await row(.shuffleSongs); await press(.select, 1.5); await home()
            }
            mark("\(look) hard spin"); await newLibrary(SimHuntLibrary.make(albums: 1_000)); await wait(2)
            await row(.songs); await press(.select, 1)
            for each in [2, 5] {
                mark("\(look) hard spin \(each) down"); await burst(80, each: each); await wait(0.7)
                mark("\(look) hard spin \(each) up"); await burst(-60, each: each); await wait(0.7)
            }
            await home()
            mark("\(look) slow reads"); await newLibrary(SimHuntLibrary.make(albums: 1_000), slow: 1_500); await wait(1)
            for target in [Row.songs, .coverFlow, .artists, .playlists] {
                await row(target)
                mark("\(look) slow \(target)"); await press(.select, 2.4); await press(.menu, 0.8); await home()
            }
            mark("\(look) offline"); finger(.networkPath(satisfied: false)); await wait(1)
            await row(.playlists); await press(.select, 1); await press(.menu, 1); finger(.networkPath(satisfied: true)); await wait(0.6)
            mark("\(look) shuffle while it reads"); await newLibrary(SimHuntLibrary.make(albums: 1_000), slow: 1_500); await wait(0.3)
            await row(.shuffleSongs); await press(.select, 3); await home()
            mark("\(look) failed reads"); await newLibrary(SimHuntLibrary.make(albums: 1_000), fails: true); await wait(1)
            for target in [Row.songs, .coverFlow, .playlists] {
                await row(target)
                mark("\(look) failed \(target)"); await press(.select, 1.5); await press(.select, 0.8); await home()
            }
        }
        // Last, because the walk cannot turn the real switch back: access is off, then on at a return to the app.
        mark("no access, light"); await newLibrary([], lists: 0, login: .denied); await wait(2)
        await turn(3, 0.1); await press(.menu, 0.8)
        look(dark: true); mark("no access, dark"); await wait(1.2)
        mark("access back"); (SimHuntLibrary.songs, SimHuntLibrary.lists, SimHuntLibrary.login) = (SimHuntLibrary.make(albums: 1_000), SimHuntLibrary.names(12), .ok)
        finger(.activated); await wait(3)
    }
}
#endif
