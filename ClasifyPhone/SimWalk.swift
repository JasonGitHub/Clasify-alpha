// Hand mode (SimHand.swift): also in every Debug build for the Simulator, never on a device.
// TestFlight archives Release and the store build has STORE, not DEBUG: compiled out there.
#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import ClasifyShell
import ClasifySkins
import CoreGraphics
import Foundation
import ImageIO
import Synchronization
import UIKit
import UniformTypeIdentifiers

/// The Simulator walk (plan /mnt/project-files/builder4/sim-walk/plan.md, CTO-approved 12-20):
/// only in a build with the Swift condition `SIM_WALK`, which only the phone.yml Simulator
/// build sets (never TestFlight), and only with the launch argument `-SimWalk`. Then the store
/// gets a fake library (12 playlists, 80 albums, 960 songs) and a silent player, the covers come
/// from `SimWalkCovers` (real address sizes, JPEG bytes of a real size, 40 ms wait), each play
/// log line also goes to stdout ("SimWalk-log …"), and `SimWalkRun` walks the screens through
/// `store.send`. scripts/simwalk/check.py reads that output.
enum SimWalk {
    static let on = ProcessInfo.processInfo.arguments.contains("-SimWalk")
    /// Hand mode (scheme "myPod iPhone (fake music)"): the fake library, player and covers of
    /// `SimHand`, and the person drives the app. Never together with the walk.
    static let hand = !on && ProcessInfo.processInfo.arguments.contains("-FakeMusic")
    /// The walk or hand mode: fake music, no Apple Music account.
    static let fake = on || hand

    /// The play log's copy of each line to stdout, which `simctl launch --console-pty` keeps on
    /// the runner. Nothing is written on the simulated phone.
    static let echo: @Sendable (String, Bool) -> Void = { line, _ in
        FileHandle.standardOutput.write(Data(("SimWalk-log " + line + "\n").utf8))
    }

    static let coverFetch: ArtworkLoader.CoverFetch = { url in await SimWalkCovers.shared.bytes(for: url) }

    /// Album `a`'s cover address at `side` pixels, in the form of an Apple Music artwork URL.
    static func cover(_ a: Int, _ side: Int) -> String {
        "https://is1-ssl.mzstatic.com/image/thumb/SimWalk/a\(a)/\(side)x\(side)bb.jpg"
    }
}

/// The CPU time that the Mac and this app have used so far (a Simulator app is a process of the Mac).
struct SimWalkCPU {
    private let at = ContinuousClock.now
    /// Ticks of all cores: user, system, idle, nice. Nil when the system gives none.
    private let mac = Self.ticks()
    private let app = Self.appSeconds()

    /// The use since this was made, both in percent of all cores.
    var since: String {
        let cores = Double(ProcessInfo.processInfo.activeProcessorCount)
        let wall = (ContinuousClock.now - at) / .seconds(1)
        var load = [0.0, 0, 0]
        getloadavg(&load, 3)
        var busy = "not known"
        if let old = mac, let new = Self.ticks() {
            let used = zip(new, old).map { Double($0 &- $1) }  // the counters can wrap
            let all = used.reduce(0, +)
            if all > 0 { busy = "\(Int(100 * (all - used[2]) / all)) %" }
        }
        let own = Int(100 * (Self.appSeconds() - app) / (wall * cores))
        return "; CPU since then, of \(Int(cores)) cores: Mac \(busy), this app \(own) %, load \(Int(load[0]))"
    }

    private static let host = mach_host_self()  // asked for once: each call adds a reference to the port

    private static func ticks() -> [UInt32]? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        let t = info.cpu_ticks
        return result == KERN_SUCCESS ? [t.0, t.1, t.2, t.3] : nil
    }

    private static func appSeconds() -> Double {
        var use = rusage()
        getrusage(RUSAGE_SELF, &use)
        return [use.ru_utime, use.ru_stime].reduce(0) { $0 + Double($1.tv_sec) + Double($1.tv_usec) / 1e6 }
    }
}

/// JPEG bytes for a cover address: the size in its last part ("1200x1200bb.jpg"), a noise
/// picture tinted per album, so the bytes are near a real cover's (hundreds of KB at 1200).
actor SimWalkCovers {
    static let shared = SimWalkCovers()
    private var made: [String: Data] = [:]
    private var logged: Set<Int> = []

    func bytes(for url: URL) async -> Data? {
        try? await Task.sleep(for: .milliseconds(40))  // as a fast network
        let key = url.absoluteString
        if let data = made[key] { return data }
        let parts = url.pathComponents
        guard parts.count >= 2, let side = Int(parts[parts.count - 1].prefix { $0.isNumber }), side > 0, side <= 2000,
              let album = Int(parts[parts.count - 2].dropFirst()) else { return nil }
        guard let data = Self.jpeg(side: side, tint: album) else { return nil }
        made[key] = data
        if logged.insert(side).inserted { PlayLog.shared.add("simwalk cover bytes: \(side)x\(side) \(data.count) bytes") }
        return data
    }

    /// A 128 px noise tile in the album's tint, drawn tiled over the whole side (fast also in a
    /// debug build), then JPEG at 0.8.
    private static func jpeg(side: Int, tint: Int) -> Data? {
        let tileSide = 128
        var pixels = [UInt8](repeating: 255, count: tileSide * tileSide * 4)
        var seed = UInt32(truncatingIfNeeded: 2_654_435_761 &* (tint + 1))
        let flat = SimWalkMoves.tint(tint), shift: UInt32 = flat == nil ? 26 : 27  // asked once, not for each pixel
        let base = flat ?? (UInt8(truncatingIfNeeded: tint * 47), UInt8(truncatingIfNeeded: tint * 91), UInt8(truncatingIfNeeded: tint * 13))
        for i in stride(from: 0, to: pixels.count, by: 4) {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let n = UInt8(truncatingIfNeeded: seed >> shift)  // 0...63, or 0...31
            pixels[i] = base.0 &+ n; pixels[i + 1] = base.1 &+ n; pixels[i + 2] = base.2 &+ n
        }
        let space = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.noneSkipLast.rawValue
        let data = NSMutableData()
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let tile = CGImage(width: tileSide, height: tileSide, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: tileSide * 4,
                                 space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider, decode: nil,
                                 shouldInterpolate: false, intent: .defaultIntent),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info)
        else { return nil }
        context.draw(tile, in: CGRect(x: 0, y: 0, width: tileSide, height: tileSide), byTiling: true)
        if flat != nil {  // a white line down the middle: the film shows where the pan is
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: side / 2 - side / 80, y: 0, width: side / 40, height: side))
        }
        guard let image = context.makeImage(),
              let out = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(out, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        return CGImageDestinationFinalize(out) ? data as Data : nil
    }
}

/// 80 albums of 12 songs, 12 playlists of 25 songs. Even albums have a 1200 px large cover, odd
/// ones 1320 px (both seen in Jason's 153 log); the small cover is 300 px, as the app asks (a
/// 640 px small cover went to the large cache, which a real small cover never does).
@MainActor final class SimWalkLibrary: Library {
    static let albums = 80, perAlbum = 12, playlistCount = 12, perPlaylist = 25
    static let songs: [Track] = (0..<albums).flatMap { a in
        let album = Album(id: "applemusic:album:sw\(a)", name: "Walk Album \(a)", artist: "Walk Artist \(a % 20)")
        return (0..<perAlbum).map { n in
            Track(id: "applemusic:song:sw\(a * perAlbum + n)", title: "Walk Song \(a)-\(n + 1)", artist: "Walk Artist \(a % 20)",
                  duration: 200, coverID: SimWalk.cover(a, 300), album: album, disc: 1, number: n + 1,
                  largeCoverID: SimWalk.cover(a, a % 2 == 0 ? 1200 : 1320))
        }
    }
    static let lists: [Playlist] = (0..<playlistCount).map {
        Playlist(id: "applemusic:playlist:sw\($0)", name: "Walk List \($0 + 1)", tracks: [], trackCount: perPlaylist)
    }

    /// CLA-393 (report only): called once, on the main actor, when the next album read answers,
    /// so the walk can press MENU while the store prepares that answer off the main thread.
    static var onAlbumAnswer: (@MainActor (String) -> Void)?

    /// #1425: the walk's large library in place of this one (`SimWalkRun.large`).
    static var large: SimWalkLarge?
    /// #1453: the songs of the walk's own files in place of this one (`SimWalkRun.own`).
    /// Also the songs of the moving-screen check (`SimWalkMoves`).
    static var own: [Track]? = SimWalkMoves.songs

    let words = LibraryWords.appleMusic
    var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)?

    func playlists() async -> [Playlist]? { await read(nil); return Self.large?.playlists() ?? (Self.own == nil ? Self.lists : []) }
    func rereadPlaylists() async -> [Playlist]? { await playlists() }
    func reread(_ playlist: String) async -> [Track]? { await tracks(of: playlist) }
    func track(_ id: String) async -> Track? { (Self.own ?? Self.songs).first { $0.id == id } }
    /// As the app's library: the one song, before any list.
    func resumeSong(_ id: String, in list: String) async -> [Track]? { await track(id).map { [$0] } }
    func prefetch() async -> LibraryCount { LibraryCount(playlists: Self.lists, songs: Self.songs) }
    func logIn(page: String?) async -> LoginResult { .ok }
    func cancelLogIn() async {}
    func restoreSession() async -> LoginResult { .ok }
    func logOut() { Self.large?.logOut() }

    func tracks(of playlist: String) async -> [Track]? {
        await read(playlist)
        if let large = Self.large { return await large.tracks(of: playlist) }
        let songs: [Track]
        if let own = Self.own {
            songs = Album.isID(playlist) ? Album.songs(playlist, in: own) : Playlist.isArtistID(playlist) ? [] : own
        } else if Album.isID(playlist) {
            songs = Album.songs(playlist, in: Self.songs)
        } else if playlist.hasPrefix("applemusic:playlist:sw"), let p = Int(playlist.dropFirst("applemusic:playlist:sw".count)) {
            let start = (p * 37) % Self.songs.count
            songs = (0..<Self.perPlaylist).map { Self.songs[(start + $0 * 7) % Self.songs.count] }
        } else if Playlist.isArtistID(playlist) {
            songs = []
        } else {
            songs = Self.songs  // Albums, Songs, the All list, Liked Songs
        }
        onProgress?(playlist, songs.count, songs.count, Set(songs.compactMap(\.album)).count)
        if Album.isID(playlist), let answered = Self.onAlbumAnswer {  // CLA-393
            Self.onAlbumAnswer = nil
            answered(playlist)
        }
        return songs
    }

    /// A read takes a moment, as MusicKit's.
    private func read(_ list: String?) async {
        try? await Task.sleep(for: .milliseconds(SimWalkMoves.mode == nil ? 150 : SimWalkMoves.delay(of: list)))
    }
}

/// Plays nothing. A load reports the song as playing, then a time each second.
@MainActor final class SimWalkPlayer: Player {
    var send: ((Action) -> Void)?
    private var playing: (id: String, generation: Int)?
    private var clock: Task<Void, Never>?
    /// The loads so far, for the walk: covers that land start none (#1425).
    private(set) static var loads = 0

    func load(trackID: String, context: String?, autoplay: Bool, generation: Int) {
        Self.loads += 1
        playing = (trackID, generation)
        clock?.cancel()
        clock = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            self?.send?(.trackChanged(trackID, playing: autoplay, generation: generation))
            var t = 0.0
            while autoplay, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                t += 1
                if !Task.isCancelled { self?.send?(.position(t, generation: generation)) }
            }
        }
    }
    func pause() { clock?.cancel() }
    func resume() {
        if let playing { load(trackID: playing.id, context: nil, autoplay: true, generation: playing.generation) }
    }
    func stop() { clock?.cancel(); playing = nil }
    func next(generation: Int) {}
    func prev(generation: Int) {}
    func setShuffle(_ on: Bool) {}
    func setRepeat(_ mode: RepeatMode) {}
    func seek(to seconds: Double, generation: Int) {}
    func setVolume(_ percent: Int) {}
}

/// #1228 sound checks (Jason OK 15:41 JST 12-23): the phone's click sounds and haptic taps in the
/// walk, one play log line each ("simwalk sound: click (skin)", "simwalk sound: tap (press)").
/// `PhoneHaptics` and the walk's finger (`PhoneModel.walkFinger`) call it; only with `-SimWalk`.
@MainActor enum SimWalkSound {
    private(set) static var clicks = 0, taps = 0
    /// CLA-414: when each click was asked for (`systemUptime`).
    private(set) static var clickedAt: [Double] = []

    static func click(_ from: String) {
        guard SimWalk.on else { return }
        clicks += 1
        clickedAt.append(ProcessInfo.processInfo.systemUptime)
        PlayLog.shared.add("simwalk sound: click (\(from))")
    }

    static func tap(_ event: HapticFeel.Event) {
        guard SimWalk.on else { return }
        taps += 1
        PlayLog.shared.add("simwalk sound: tap (\(event))")
    }
}

/// The walk (plan section 2, CTO points 2 and 3): each step writes "simwalk step <name>: ok" or
/// ": fail, screen …"; still screens are between "simwalk still: begin" and "… end"; the last
/// line is "simwalk done", then the app quits.
@MainActor final class SimWalkRun {
    let store: Store
    /// #1228: a finger on the skin: the skin's click, the phone's tap, then the store.
    private let finger: @MainActor (Action) -> Void
    var s: AppState { store.state }
    private let started = Date()
    /// Seconds since the walk began.
    var elapsed: Double { Date().timeIntervalSince(started) }

    init(store: Store, finger: @escaping @MainActor (Action) -> Void) {
        self.store = store
        self.finger = finger
    }

    static func start(store: Store, finger: @escaping @MainActor (Action) -> Void) {
        let run = SimWalkRun(store: store, finger: finger)
        Task { @MainActor in
            await run.walk()
            PlayLog.shared.add("simwalk done")
            try? await Task.sleep(for: .seconds(1))
            exit(0)
        }
    }

    private func walk() async {
        PlayLog.shared.add("simwalk start")
        // With Reduce Motion on, the covers and slides stand still and a motion check proves nothing.
        PlayLog.shared.add("simwalk reduce motion: \(UIAccessibility.isReduceMotionEnabled ? "on" : "off")")
        if let mode = SimWalkMoves.mode { return await moves(mode) }
        await probe()
        watchUtility()
        step("main", await reachMain())
        await still(2)  // the main menu's covers land
        await sideways()

        // Lists: push and Back.
        step("playlists", await open({ $0 == .playlists }, { $0 == .playlists }))
        await textSize()
        step("playlist", await open({ if case .playlist = $0 { true } else { false } }, { if case .tracks = $0 { true } else { false } }))
        step("playlist back", await back(to: { $0 == .playlists }))
        step("playlists back", await back(to: { $0 == .main }))
        step("albums", await open({ $0 == .albums }, { $0 == .albums }))
        step("album", await open({ if case .album = $0 { true } else { false } }, { $0 != .albums }))
        await wait(0.5)
        step("albums back", await backToMain())

        // CLA-393 (report only): a Back while a prepared read lands. Open an album not read yet
        // and press MENU 30 ms after its read answers: the store prepares that answer off the
        // main thread, and it lands while the Back moves (the 156 walk's pop seq 9 bounce).
        // Lines "simwalk back at landing ...", not steps: a timing case, so it never fails the run.
        // check.py counts the stalls from "begin" to the summary line on their own line.
        PlayLog.shared.add("simwalk back at landing: begin")
        let albums = await open({ $0 == .albums }, { $0 == .albums })
        let read = s.loadedTracks
        SimWalkLibrary.onAlbumAnswer = { _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(30))
                PlayLog.shared.add("simwalk back at landing: menu 30 ms after the album answer")
                self.send(.menu)
            }
        }
        let opened = await open({ if case .album(let id) = $0 { !read.contains(id) } else { false } }, { $0 != .albums })
        let landed = await until(3) { self.s.top.screen == .albums }
        SimWalkLibrary.onAlbumAnswer = nil
        let home = await backToMain()
        PlayLog.shared.add("simwalk back at landing: albums \(albums ? "yes" : "no"), album \(opened ? "yes" : "no"), "
                           + "back \(landed ? "yes" : "no"), main \(home ? "yes" : "no")")

        // 3 fast Backs: 3 pushes, then MENU 3 times 80 ms apart.
        var pushed = 0
        if await open({ $0 == .playlists }, { $0 == .playlists }) { pushed += 1 }
        if await open({ if case .playlist = $0 { true } else { false } }, { if case .tracks = $0 { true } else { false } }) { pushed += 1 }
        if await open({ if case .track = $0 { true } else { false } }, { $0 == .now }) { pushed += 1 }
        await wait(0.6)
        for _ in 0..<pushed {
            send(.menu)
            await wait(0.08)
        }
        // Codex on #1126: the 3 MENU presses alone must reach the main menu, before any repair.
        let backHome = await until(1.5) { self.s.top.screen == .main && self.s.stack.count == 1 }
        step("3 fast backs (\(pushed) pushes)", pushed == 3 && backHome)
        step("fast backs main", await backToMain())

        // Cover Flow: open, glide, a swipe, close.
        step("cover flow", await open({ $0 == .coverFlow }, { $0 == .coverFlow }))
        await wait(1.5)
        for _ in 0..<40 { send(.wheel(1)); await wait(0.03) }
        await wait(1)
        for _ in 0..<40 { send(.wheel(-1)); await wait(0.03) }
        await wait(1)
        send(.flowDrag(travel: 0)); await wait(0.05)
        send(.flowDrag(travel: -2)); await wait(0.05)
        send(.flowLift(velocity: -20))
        await wait(2.5)
        step("cover flow glide", s.top.screen == .coverFlow)
        // The 153 loop needs 2 large covers on each side of the middle (5 do not fit the 20 MB
        // large cache): after the glide the walk is back on the first album, which has none on
        // its left. So go to the middle album first, slowly, and let its covers land.
        step("cover flow middle", await toMiddle())

        // Album panel, a song start, Now Playing by flight, a still Now Playing (the 153 loop).
        send(.select)
        step("album panel", await until(3) { if case .albumPanel = self.s.top.screen { true } else { false } })
        await wait(0.8)
        send(.wheel(1)); await wait(0.3)
        let before = s.playGen
        send(.select)
        // Codex on #1126: `play` sets `current` and pushes `.now` before the load, and the fast
        // pushes left a song in `current`: wait for a new load that the player has answered.
        let asked = s.playGen > before && s.loadPending
        let answered = await until(4) { self.s.current != nil && !self.s.loadPending }
        step("song start", asked && answered)
        step("now playing over the panel", await until(4) { self.s.top.screen == .now && self.s.nowOverPanel })
        await shot("now-over-panel")
        await still(3.5)
        // #1293 (CTO 12-24, film for Designer 2): only when the workflow asks (label "simwalk-film").
        if CommandLine.arguments.contains("-SimWalkFilm") { await film() }

        // MENU: fly back to the panel, flip to Cover Flow. Play there: Now Playing over the covers.
        send(.menu)
        step("panel again", await until(3) { if case .albumPanel = self.s.top.screen { true } else { false } })
        await wait(0.8)
        send(.menu)
        step("cover flow again", await until(3) { self.s.top.screen == .coverFlow })
        await wait(1.5)
        send(.play)
        step("now playing over the covers", await until(4) { self.s.top.screen == .now && self.s.nowOverCovers })
        await shot("now-over-covers")
        await still(3.5)
        await shot("now-over-covers-end")  // the screen at the end of the still: Now Playing, not the main menu

        // MENU back to the main menu.
        step("menu back", await backToMain())
        await still(2)
        await shot("done")
        await large()
        await own()
        await turns()
        await samplePass()
    }

    /// First build of the album screen (CTO 12:57 JST 12-23): the phone turns on its side by a
    /// real interface rotation of the scene (`requestGeometryUpdate`, through the app's own
    /// orientation mask), then the screen is used by its actions, as a finger sends them. Each
    /// step is a "simwalk step side …" line with a screenshot "side-x-…" (letters only: phone.yml reads [a-z-] names).
    private func sideways() async {
        await shot("side-a-upright")
        step("side turn", await turn(.landscapeRight) { self.s.phoneScreen == .wide && self.s.innerShows })
        PlayLog.shared.add("simwalk side: screen \(s.phoneScreen), look \(s.innerLook), allowed \(s.sidewaysAllowed)")
        await shot("side-b-turned")
        step("side albums", await until(6) { self.s.innerLook == .albums && self.s.coverFlowAlbums.count > 3 })
        await wait(1.5)  // covers land
        await shot("side-c-albums")

        // The strip: a finger drag of 2 covers toward the later albums, then a lift.
        // #1240 sound checks: each action below goes through the finger and its clicks and taps
        // are counted, as InnerSoundTests pins them (the front's Cover Flow rules, Designer 2).
        let first = s.innerIndex
        await sounds("strip drag and lift", clicks: 2, taps: 2) {  // two albums came to the middle
            self.finger(.flowDrag(travel: 0)); await self.wait(0.05)
            for k in 1...10 { self.finger(.flowDrag(travel: -0.2 * Double(k))); await self.wait(0.03) }
            self.finger(.flowLift(velocity: 0))
        }
        let swiped = await until(3) { self.s.innerIndex > first && self.innerAtRest(self.s.innerIndex) }
        step("side strip swipe (\(first) to \(s.innerIndex))", swiped)
        await wait(0.8)
        await shot("side-d-swiped")

        // A tap on the side cover to the right: it glides to the middle.
        let right = s.innerIndex + 1
        await sounds("tap side cover", clicks: 1, taps: 1) { self.finger(.flowTap(index: right)) }  // the store's step
        step("side tap side cover", await until(3) { self.innerAtRest(right) })
        await wait(0.8)
        await shot("side-e-side-cover")

        // A tap on the middle cover opens it: the song page with its songs.
        let middle = s.innerIndex
        await sounds("tap middle cover", clicks: 1, taps: 1) { self.finger(.flowTap(index: middle)) }  // a press
        let id = s.innerAlbum?.id ?? ""
        step("side open album", await until(3) { self.s.inner.open })
        step("side song list", await until(4) { self.s.innerPage == .songs && !self.s.tracks(in: id).isEmpty })
        await wait(1)
        await shot("side-f-open")

        // A song tap: it plays, the bar names it, the ring (the playhead) moves.
        let song = s.tracks(in: id).dropFirst().first
        await sounds("song row", clicks: 1, taps: 1) { self.finger(.songTap(row: 1)) }  // a press
        step("side song plays", await until(4) { self.s.current?.track == song?.id && self.s.isPlaying && !self.s.loadPending })
        step("side bar shows it", await until(2) { self.s.innerBar?.track == song?.id })
        let t0 = s.t
        step("side ring moves", await until(4) { self.s.t >= t0 + 2 })
        // #1283: a drag on the bar's progress line moves in the song with no click and no tap.
        step("side line can drag", s.innerLineCanDrag)
        let t1 = s.t
        await sounds("line drag", clicks: 0, taps: 0) {
            for f in stride(from: 0.05, through: 0.2, by: 0.05) { self.finger(.lineDrag(fraction: f)); await self.wait(0.03) }
            self.finger(.lineLift)
        }
        step("side line drag moved the song", await until(2) { self.s.t > t1 + 1 })
        await shot("side-g-playing")

        // Shuffle and Repeat in the song page header change the settings.
        let shuffle = s.shuffle, repeatMode = s.repeatMode
        await sounds("shuffle", clicks: 1, taps: 1) { self.finger(.toggleShuffle) }
        step("side shuffle key", await until(2) { self.s.shuffle != shuffle })
        await sounds("repeat", clicks: 1, taps: 1) { self.finger(.cycleRepeat) }
        step("side repeat key", await until(2) { self.s.repeatMode != repeatMode })
        await wait(0.5)
        await shot("side-h-shuffle-repeat")
        send(.toggleShuffle)
        for _ in 0..<2 where s.repeatMode != repeatMode { send(.cycleRepeat); await wait(0.2) }

        // A finger closes the page: it follows down to 0.2, then a lift.
        await sounds("page swipe close", clicks: 0, taps: 0) {  // #1229: a finger move never clicks
            for p in stride(from: 0.9, through: 0.2, by: -0.1) { self.finger(.pageDrag(progress: p)); await self.wait(0.03) }
            self.finger(.pageLift(velocity: -2))
        }
        step("side swipe page closed", await until(3) { !self.s.inner.open && self.s.innerFold(at: Date().timeIntervalSinceReferenceDate) < 0.01 })
        await wait(0.8)
        await shot("side-i-closed")

        // Upright: today's screen (the playing song shows Now Playing on the outer, F3); back on its side.
        step("side turn upright", await turn(.portrait) { self.s.phoneScreen != .wide && !self.s.innerShows })
        PlayLog.shared.add("simwalk side: upright screen \(s.phoneScreen), top \(s.top.screen)")
        await wait(1)
        await shot("side-j-upright")
        await sounds("turn on the side", clicks: 0, taps: 1) {  // CLA-462: the light tap, no click
            self.step("side turn back", await self.turn(.landscapeRight) { self.s.phoneScreen == .wide && self.s.innerLook == .albums })
        }
        await wait(1)
        await shot("side-k-turned-back")
        // CLA-463: from one side to the other: the window's size stays, one light tap.
        await sounds("flip side to side", clicks: 0, taps: 1) {
            self.step("side flip", await self.turn(.landscapeLeft) { self.way == .landscapeLeft && self.s.phoneScreen == .wide })
        }
        await wait(1)
        await sounds("flip back", clicks: 0, taps: 1) {
            self.step("side flip back", await self.turn(.landscapeRight) { self.way == .landscapeRight && self.s.phoneScreen == .wide })
        }
        await wait(1)
        await sounds("turn upright", clicks: 0, taps: 1) {
            self.step("side end upright", await self.turn(.portrait) { self.s.phoneScreen != .wide })
        }
        await wait(1)
        // CLA-461: with hold on the same request does not turn the app; after hold off it does.
        await hold(true)
        await wait(0.5)
        await sounds("turn with hold on", clicks: 0, taps: 0) {
            let turned = await self.turn(.landscapeRight, within: 2) { self.s.phoneScreen == .wide }
            self.step("side hold stays upright", self.s.hold && !turned && !self.s.innerShows)
        }
        await shot("side-l-hold")
        await hold(false)
        await wait(0.5)
        await sounds("turn after hold off", clicks: 0, taps: 1) {
            self.step("side hold off turns", await self.turn(.landscapeRight) { self.s.phoneScreen == .wide && self.s.innerShows })
        }
        step("side hold end upright", await turn(.portrait) { self.s.phoneScreen != .wide })
        await wait(1)
        step("side back to main", await backToMain())
        send(.play)  // the walk below starts its own songs
        await wait(0.5)
    }

    /// #1423: the title and MENU were drawn about 1.5 times too large. The
    /// phone's text size setting must not change the device: Playlists is drawn at the standard
    /// size twice (the control: a still screen gives the same pixels), then at a large
    /// accessibility size. The steps "text size …" compare the list side of the screen (the title
    /// with it) and the wheel (MENU).
    private func textSize() async {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else {
            return step("text size (no window)", false)
        }
        await wait(3)  // the scroll bar and the slide have ended
        window.traitOverrides.preferredContentSizeCategory = .large
        await wait(1)
        let first = picture(of: window)
        await wait(1)
        let again = picture(of: window)
        window.traitOverrides.preferredContentSizeCategory = .accessibilityMedium
        await wait(1)
        let large = picture(of: window)
        await shot("text-size-large")
        window.traitOverrides.remove(UITraitPreferredContentSizeCategory.self)
        await wait(0.5)
        for (name, part) in [("list", CGRect(x: 0, y: 0, width: 0.45, height: 0.5)), ("wheel", CGRect(x: 0, y: 0.55, width: 1, height: 0.45))] {
            let still = Self.changed(first, again, in: part), moved = Self.changed(first, large, in: part)
            step("text size control \(name) (\(still) pixels)", still >= 0 && still <= 50)
            step("text size \(name) (\(moved) pixels changed)", moved >= 0 && moved <= 50)
        }
    }

    /// The window as it shows, 1 pixel per point: RGBA bytes.
    private func picture(of window: UIWindow) -> (width: Int, height: Int, bytes: [UInt8])? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        guard let cg = image.cgImage else { return nil }
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                                          bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            return true
        }
        return drawn ? (cg.width, cg.height, bytes) : nil
    }

    /// How many pixels of `part` (shares of the window) differ by more than 24 in a channel; -1
    /// when a picture is missing or the sizes differ.
    private static func changed(_ a: (width: Int, height: Int, bytes: [UInt8])?, _ b: (width: Int, height: Int, bytes: [UInt8])?,
                                in part: CGRect) -> Int {
        guard let a, let b, a.width == b.width, a.height == b.height else { return -1 }
        var count = 0
        for y in Int(part.minY * Double(a.height))..<Int(part.maxY * Double(a.height)) {
            for x in Int(part.minX * Double(a.width))..<Int(part.maxX * Double(a.width)) {
                let i = (y * a.width + x) * 4
                if (0..<3).contains(where: { abs(Int(a.bytes[i + $0]) - Int(b.bytes[i + $0])) > 24 }) { count += 1 }
            }
        }
        return count
    }

    /// #1293 (CTO 12-24): a film of the standard turn, for Designer 2's mock. Now Playing with a
    /// song, upright; the workflow starts `simctl io recordVideo`; the phone turns on its side,
    /// holds 2 s, turns back; the workflow stops the film. Each line gives its time from the
    /// moment the workflow said the film runs, so the turns can be found in the film.
    private func film() async {
        guard await filmSignal("start") else { return step("film turn and back", false) }
        let start = Date()
        func at() -> String { String(format: "%.2f s", Date().timeIntervalSince(start)) }
        await wait(1)
        PlayLog.shared.add("simwalk film: turn sideways asked at \(at())")
        let side = await turn(.landscapeRight) { self.s.phoneScreen == .wide }
        PlayLog.shared.add("simwalk film: sideways \(side ? "seen" : "not seen") at \(at())")
        await wait(2)
        PlayLog.shared.add("simwalk film: turn upright asked at \(at())")
        let up = await turn(.portrait) { self.s.phoneScreen != .wide }
        PlayLog.shared.add("simwalk film: upright \(up ? "seen" : "not seen") at \(at())")
        await wait(1.5)
        PlayLog.shared.add("simwalk film: end at \(at())")
        let written = await filmSignal("stop")
        step("film turn and back", side && up && written && s.top.screen == .now)
    }

    /// Asks the workflow to start or stop the film (phone.yml watches for "simwalk film: <word>")
    /// and waits until it says done: the file "simwalk-film-<word>" in the tmp folder. At most 30 s.
    private func filmSignal(_ word: String) async -> Bool {
        let done = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("simwalk-film-\(word)")
        try? FileManager.default.removeItem(at: done)
        PlayLog.shared.add("simwalk film: \(word)")
        let ok = await until(30) { FileManager.default.fileExists(atPath: done.path) }
        PlayLog.shared.add("simwalk film \(word): " + (ok ? "done" : "no answer in 30 s"))
        return ok
    }

    /// #1228 sound checks: runs `act` (a finger's actions), then logs and checks its click sounds
    /// and haptic taps (`SimWalkSound`), a step "side sound <name>". A tap comes 30 ms after its
    /// click (#1492) and later on a busy runner (CLA-450), so this waits for the wanted counts, at
    /// most 3 s. Then 0.1 s more: a store's late step or a tap too many would count too.
    private func sounds(_ name: String, clicks: Int, taps: Int, _ act: () async -> Void) async {
        let (c0, t0) = (SimWalkSound.clicks, SimWalkSound.taps)
        await act()
        _ = await until(3) { SimWalkSound.clicks - c0 >= clicks && SimWalkSound.taps - t0 >= taps }
        await wait(0.1)
        let c = SimWalkSound.clicks - c0, t = SimWalkSound.taps - t0
        step("side sound \(name) (\(c) clicks, \(t) taps; want \(clicks), \(taps))", c == clicks && t == taps)
    }

    /// CLA-468: the hold switch moves with the Clicker on: one tap, and no click from any place.
    private func hold(_ on: Bool) async {
        let name = on ? "hold on" : "hold off", clicks = Clicker.shared.asked
        await sounds(name, clicks: 0, taps: 1) { self.send(.setHold(on)) }
        let more = Clicker.shared.asked - clicks
        step("\(name) makes no click (\(more) asked, Clicker \(s.clicker ? "on" : "off"))", s.hold == on && s.clicker && more == 0)
    }

    /// The strip at rest with album `index` in the middle.
    private func innerAtRest(_ index: Int) -> Bool {
        s.innerIndex == index && s.inner.drag == nil && s.inner.glide.map { abs($0.pos(at: Date().timeIntervalSinceReferenceDate) - $0.target) < 0.01 } ?? true
    }

    /// The way iOS shows the app's scene now.
    private var way: UIInterfaceOrientation? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.effectiveGeometry.interfaceOrientation
    }

    /// Turns the app's scene to `orientations` (the same request a rotation lock change makes:
    /// iOS asks the app's orientation mask) and waits up to `limit` seconds for `done`. Any error iOS gives is
    /// logged (fixed words and its code only).
    private func turn(_ orientations: UIInterfaceOrientationMask, within limit: Double = 5, _ done: @escaping () -> Bool) async -> Bool {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            PlayLog.shared.add("simwalk turn: no scene")
            return false
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientations)) { error in
            let code = (error as NSError).code
            Task { @MainActor in PlayLog.shared.add("simwalk turn: refused, code \(code)") }
        }
        let ok = await until(limit, done)
        PlayLog.shared.add("simwalk turn: \(orientations == .portrait ? "upright" : "on its side") "
                           + (ok ? "done" : "not done") + ", screen \(s.phoneScreen)")
        return ok
    }

    /// CLA-385 (report only): a second pass of the flight to Now Playing, its still and MENU back
    /// (fly back, flip), while macOS `sample` records the app. It comes after the checked pass,
    /// so sampling cannot change the checked numbers. Its lines are "simwalk sample pass", not
    /// steps: a miss here does not fail the walk. It is the walk's last part (#1495): `spindump` works
    /// on for over a minute after its 10 s, and must not take the runner's CPU from checked steps.
    /// Only when asked for, with the launch argument `-SimWalkSample`: the job waited 6 to 10
    /// minutes for `spindump` to write its file.
    private func samplePass() async {
        guard CommandLine.arguments.contains("-SimWalkSample") else { return PlayLog.shared.add("simwalk sample pass: NOT RUN, not asked for (-SimWalkSample)") }
        // phone.yml ends the app 300 s after its start.
        guard elapsed < 240 else { return PlayLog.shared.add("simwalk sample pass: NOT RUN, the walk took \(Int(elapsed)) s") }
        SimWalkLibrary.own = nil
        guard await account(nil) else { return PlayLog.shared.add("simwalk sample pass: NOT RUN, the small library did not come back") }
        guard await sample("now-flight", seconds: 10) else { return }
        func note(_ name: String, _ ok: Bool) { PlayLog.shared.add("simwalk sample pass \(name): " + (ok ? "ok" : "fail, screen \(s.top.screen)")) }
        note("cover flow", await open({ $0 == .coverFlow }, { $0 == .coverFlow }))
        await wait(1)
        send(.select)
        note("album panel", await until(3) { if case .albumPanel = self.s.top.screen { true } else { false } })
        await wait(0.8)
        send(.wheel(1)); await wait(0.3)
        send(.select)
        note("now playing over the panel", await until(4) { self.s.top.screen == .now && self.s.nowOverPanel })
        await wait(2)
        send(.menu)
        note("fly back", await until(3) { if case .albumPanel = self.s.top.screen { true } else { false } })
        await wait(1)
        send(.menu)
        note("flip", await until(3) { self.s.top.screen == .coverFlow })
        await wait(1.5)
        PlayLog.shared.add("simwalk sample: end")
        note("back to main", await backToMain())
        await wait(3)  // the sampler ends before the app does
    }

    /// The number of the last utility task of `watchUtility` that ran.
    nonisolated private static let utilityRan = Atomic<Int>(0)

    /// #1495 (report only): the quiet reads are utility tasks. On #1490 (run 52466645252, attempt 2)
    /// none of them ended for 64 s, and no line said why. Every 0.5 s this starts an empty utility
    /// task. One that has not run after 2 s gives a line, then one after 5 s and every 10 s, and a line
    /// when it runs. From 5 s on the line says who used the Mac's CPU since the task started (CLA-421).
    private func watchUtility() {
        Task { @MainActor in
            for n in 1... {
                let asked = Date(), cpu = SimWalkCPU()
                var next = 2.0
                Task.detached(priority: .utility) { Self.utilityRan.store(n, ordering: .relaxed) }
                while Self.utilityRan.load(ordering: .relaxed) < n {
                    await wait(0.1)
                    let late = Date().timeIntervalSince(asked)
                    if late >= next {
                        PlayLog.shared.add("simwalk utility: a task has not run for \(Int(late)) s\(late < 5 ? "" : cpu.since)")
                        next = late < 5 ? 5 : late + 10
                    }
                }
                let took = Date().timeIntervalSince(asked)
                if next > 2 { PlayLog.shared.add("simwalk utility: the task ran after \(Int(took * 1000)) ms\(took < 5 ? "" : cpu.since)") }
                await wait(0.5)
            }
        }
    }

    /// Runner speed (report only; Builder 3: the same code ran 5-10x slower on some runners).
    /// A fixed pure-Swift loop, timed once on the main thread and once off it, so each walk's
    /// fps and stall numbers can be read against the runner's speed.
    private func probe() async {
        let clock = ContinuousClock()
        var sum: UInt64 = 0
        let onMain = clock.measure { sum ^= Self.probeWork() }
        let (offMain, off) = await Task.detached { () -> (Duration, UInt64) in
            var r: UInt64 = 0
            let d = ContinuousClock().measure { r = SimWalkRun.probeWork() }
            return (d, r)
        }.value
        func ms(_ d: Duration) -> Int { Int(d.components.seconds * 1000 + d.components.attoseconds / 1_000_000_000_000_000) }
        // The check value uses both results, so neither loop can be left out by the compiler.
        PlayLog.shared.add("simwalk probe: main \(ms(onMain)) ms, off main \(ms(offMain)) ms (check \((sum ^ off) & 0xff))")
    }

    /// 4 million steps of a 64-bit mix; the result is used, so the loop is not taken out.
    @inline(never) nonisolated static func probeWork() -> UInt64 {
        var x: UInt64 = 0x9E37_79B9_7F4A_7C15
        for i in 0..<UInt64(4_000_000) {
            x ^= x &<< 13; x ^= x &>> 7; x ^= x &<< 17
            x &+= i
        }
        return x
    }

    /// Asks the workflow to start `sample` for `seconds` (phone.yml watches for this line) and
    /// waits until it says the sampler runs: the file "simwalk-sample-<name>" in the tmp folder.
    private func sample(_ name: String, seconds: Int) async -> Bool {
        let started = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("simwalk-sample-\(name)")
        try? FileManager.default.removeItem(at: started)
        PlayLog.shared.add("simwalk sample: \(name) \(seconds)")
        let ok = await until(30) { FileManager.default.fileExists(atPath: started.path) }
        PlayLog.shared.add("simwalk sample \(name): " + (ok ? "runs" : "did not start in 30 s"))
        return ok
    }

    /// Cover Flow's middle album under the selection, one wheel step at a time, then 2 s for
    /// its covers to land. The line names the place, never the album.
    private func toMiddle() async -> Bool {
        let middle = s.coverFlowAlbums.count / 2
        for _ in 0..<120 where s.top.screen == .coverFlow && s.top.sel != middle {
            send(.wheel(s.top.sel < middle ? 1 : -1))
            await wait(0.12)
        }
        PlayLog.shared.add("simwalk cover flow at \(s.top.sel) of \(s.coverFlowAlbums.count)")
        await wait(2)
        return s.top.screen == .coverFlow && s.top.sel == middle && middle >= 2
    }

    /// Asks the workflow for a screenshot (phone.yml watches for this line), then waits for it.
    /// A screenshot takes 2-13 s on the runner (set 154 walk), so the walk holds still until the
    /// workflow says it is taken: phone.yml makes the file "simwalk-shot-<name>" in the app's tmp
    /// folder after the shot. At most 30 s.
    func shot(_ name: String) async {
        let done = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("simwalk-shot-\(name)")
        try? FileManager.default.removeItem(at: done)
        PlayLog.shared.add("simwalk shot: \(name)")
        let start = Date()
        let taken = await until(30) { FileManager.default.fileExists(atPath: done.path) }
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        PlayLog.shared.add("simwalk shot \(name): " + (taken ? "taken in \(ms) ms" : "not taken in 30 s"))
    }

    func step(_ name: String, _ ok: Bool) {
        PlayLog.shared.add("simwalk step \(name): " + (ok ? "ok" : "fail, screen \(s.top.screen)"))
    }

    func send(_ action: Action) { store.send(action) }

    func wait(_ seconds: Double) async { try? await Task.sleep(for: .milliseconds(Int(seconds * 1000))) }

    /// A still screen for `seconds`: no press, no move (check.py counts cover reloads here).
    private func still(_ seconds: Double) async {
        PlayLog.shared.add("simwalk still: begin")
        await wait(seconds)
        PlayLog.shared.add("simwalk still: end")
    }

    func until(_ seconds: Double, _ ok: () -> Bool) async -> Bool {
        for _ in 0..<Int(seconds * 20) {
            if ok() { return true }
            await wait(0.05)
        }
        return ok()
    }

    /// The main menu, signed in with the fake library. A first launch may show Hello and its
    /// steps first: a Center press every 2 s moves them on.
    func reachMain() async -> Bool {
        for _ in 0..<30 {
            if s.top.screen == .main, s.stack.count == 1, s.playlistsLoaded { return true }
            if s.top.screen != .main { send(.select) }
            await wait(2)
        }
        return false
    }

    /// The first row that `row` matches comes under the selection, one wheel step at a time
    /// (no quick steps), then Center; true when the screen `screen` matches shows within 3 s.
    func open(_ row: (Row) -> Bool, _ screen: @escaping (Screen) -> Bool) async -> Bool {
        let before = s.stack.count
        for _ in 0..<5 {  // the list may still be loading
            if s.rows(for: s.top).contains(where: row) { break }
            await wait(0.5)
        }
        guard let index = s.rows(for: s.top).firstIndex(where: row) else { return false }
        for _ in 0..<80 where s.top.sel != index {
            send(.wheel(s.top.sel < index ? 1 : -1))
            await wait(0.12)
        }
        guard s.top.sel == index else { return false }
        send(.select)
        return await until(3) { self.s.stack.count > before && screen(self.s.top.screen) }
    }

    private func back(to screen: @escaping (Screen) -> Bool) async -> Bool {
        send(.menu)
        return await until(3) { screen(self.s.top.screen) }
    }

    func backToMain() async -> Bool {
        for _ in 0..<6 where s.top.screen != .main {
            send(.menu)
            await wait(0.8)
        }
        return await until(2) { self.s.top.screen == .main }
    }
}
#endif
