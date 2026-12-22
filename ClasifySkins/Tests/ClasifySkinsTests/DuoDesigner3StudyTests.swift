import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1157 STUDY ONLY (draft PR, not to merge): Designer 3's numbers for the 4:3 screen (300 x 225).
/// (1) The first run "Music" at 225: the word's middle at y 106, the silk and the covers at 0.74
/// of their heights (Hello's silk too). (2) The song panel at 4:3 on the Mac and the iPhone: 188
/// high, top bar 44, rows 24, the playing-song bar 24 with its line. The tall phone screen keeps
/// today's look. PNGs to `SNAPSHOT_DIR/duo-4x3/designer3/`.
extension PocketSnapshotTests {
    /// The song panel's 4:3 numbers, as the study gives them to a body.
    static func designer3Panel(_ m: PocketMeasures) -> PocketMeasures {
        var m = m
        (m.panelMin, m.panelMax, m.panelBar, m.panelRow, m.panelNowBar) = (188, 188, 44, 24, 24)
        return m
    }

    @discardableResult
    func designer3Shot(_ view: some View, size: CGSize, scale: CGFloat, _ name: String) throws -> Data {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        #expect(image.width == Int(size.width * scale), "\(name)")
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            let folder = URL(fileURLWithPath: dir).appendingPathComponent("duo-4x3/designer3")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try png.write(to: folder.appendingPathComponent("\(name).png"))
        }
        return png
    }

    /// The phone body on the Duo's outer display, with `measures` and the "Music" rule `fit`.
    func designer3Phone(_ state: AppState, measures: PocketMeasures, fit: FirstMusicFit = .today, artwork: Artwork,
                        time: Double, still: Bool = false) -> some View {
        PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneMeasures, measures)
            .environment(\.phoneSafeArea, Self.duoSafe)
            .environment(\.artwork, artwork)
            .environment(\.animationTime, time)
            .environment(\.firstMusicFit, fit)
            .environment(\.reduceMotionOverride, still)
            .background(Color.black)
    }

    /// (1) "Music" at 225 with Designer 3's numbers, and the tall screen, which must not change.
    @Test func designer3FirstRunMusic() throws {
        let music = FirstMusicSnapshotTests()
        let allowed = music.allowed(ready: 104)
        let allSet = try #require(allowed.firstRun.allSetAt)
        let exitAt = try #require(allowed.firstRun.exitAt)
        let start = 103.0  // Allow
        let moments: [(String, Double, Bool)] = [
            ("t5", start + 5, false), ("t5.5", start + 5.5, false), ("t6", start + 6, false),
            ("all-set", allSet + 0.4, false), ("light", exitAt - 0.05, false), ("still", start + FirstRunFlow.read, true),
            ("allow-after", start + 1.0 / 60, false),
        ]
        for (name, time, still) in moments {
            for scale: CGFloat in [1, 3] {
                let x = scale == 1 ? "-1x" : ""
                try designer3Shot(designer3Phone(allowed, measures: Self.duoFourThree, fit: .designer3, artwork: FirstMusicSnapshotTests.artwork,
                                                 time: time, still: still), size: Self.duoSize, scale: scale, "music-4x3-\(name)\(x)")
            }
            let tall = try designer3Shot(designer3Phone(allowed, measures: .phone, artwork: FirstMusicSnapshotTests.artwork, time: time, still: still),
                                         size: Self.duoSize, scale: 3, "music-tall-\(name)")
            let rule = try designer3Shot(designer3Phone(allowed, measures: .phone, fit: .designer3, artwork: FirstMusicSnapshotTests.artwork,
                                                        time: time, still: still), size: Self.duoSize, scale: 3, "check-tall-\(name)")
            #expect(rule == tall, "tall \(name): the rule changes the tall screen")
        }
        // Hello just before Allow (the press at 101, Allow at 103): its silk at 0.74 too.
        try AppState.$firstRunFadeOn.withValue(true) {
            var s = AppState(platform: .phone)
            s.service = .appleMusic
            let env = { (now: Double) in Dependencies(now: { now }, random: { _ in 0 }) }
            _ = reduce(&s, .libraryWords(.appleMusic), env(99))
            _ = reduce(&s, .launch, env(100))
            _ = reduce(&s, .restored(token: 1, ok: false), env(100))
            _ = reduce(&s, .select, env(101))
            for scale: CGFloat in [1, 3] {
                let x = scale == 1 ? "-1x" : ""
                try designer3Shot(designer3Phone(s, measures: Self.duoFourThree, fit: .designer3, artwork: FirstMusicSnapshotTests.artwork,
                                                 time: start - 1.0 / 60), size: Self.duoSize, scale: scale, "music-4x3-allow-before\(x)")
            }
            try designer3Shot(designer3Phone(s, measures: .phone, artwork: FirstMusicSnapshotTests.artwork, time: start - 1.0 / 60),
                              size: Self.duoSize, scale: 3, "music-tall-allow-before")
        }
    }

    /// (2) The song panel at 4:3: 3, 6, 7 and 20 songs (and 20 scrolled), with and without the
    /// playing-song bar, on the Mac body and the iPhone 4:3 body, 1x and 3x.
    @Test func designer3SongPanel() throws {
        let cases: [(String, Int, Int, Int)] = [("3", 3, 1, 0), ("6", 6, 1, 0), ("7", 7, 1, 0), ("20", 20, 1, 0), ("20-scrolled", 20, 12, 7)]
        for (name, songs, sel, off) in cases {
            for bar in [false, true] {
                // With the bar 5 rows show, so a scrolled list's first row is one further.
                let c = PanelCase(name: name, dark: false, songs: songs, scrolled: false, bar: bar, sel: sel,
                                  off: bar && off > 0 ? off + 1 : off)
                let label = "\(name)\(bar ? "-bar" : "")"
                let (mac, macArt) = panelState(c, phone: false)
                let macMeasures = Self.designer3Panel(PocketMeasures())
                #expect(AlbumPanel.height(songs: songs, bar: bar, m: macMeasures) == 188)
                let (phone, phoneArt) = panelState(c, phone: true)
                for scale: CGFloat in [1, 3] {
                    let x = scale == 1 ? "-1x" : ""
                    let macView = PocketSkin(state: mac, interactive: false)
                        .environment(\.phoneMeasures, macMeasures)
                        .environment(\.artwork, macArt)
                        .environment(\.animationTime, 1)
                    try designer3Shot(macView, size: PocketSkin.size, scale: scale, "panel-mac-\(label)\(x)")
                    try designer3Shot(designer3Phone(phone, measures: Self.designer3Panel(Self.duoFourThree), artwork: phoneArt, time: 1),
                                      size: Self.duoSize, scale: scale, "panel-phone43-\(label)\(x)")
                }
            }
        }
        // The rows' room holds whole rows: 6, or 5 over the bar.
        let m = Self.designer3Panel(PocketMeasures())
        #expect(AlbumPanel.rowsHeight(188, m: m) == 6 * 24 && AlbumPanel.rowsHeight(188, bar: true, m: m) == 5 * 24)
        let scrolled: CGFloat = AlbumPanel.scroll(off: 7, songs: 20, height: 188, m: m)
        #expect(abs(scrolled - 168) < 1e-9, "scroll \(scrolled)")
    }

    /// The screen of a 3x Duo picture (the phone body at 4:3), cropped from the whole body.
    func designer3Screen(_ view: some View, measures: PocketMeasures) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view.frame(width: Self.duoSize.width, height: Self.duoSize.height))
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        let look = PhoneLook(size: Self.duoSize, safe: Self.duoSafe, screenHeight: measures.screenHeight)
        let r = look.screen.applying(CGAffineTransform(scaleX: 3, y: 3)).integral
        return NSBitmapImageRep(cgImage: try #require(image.cropping(to: r)))
    }

    /// Film (CI only): the whole first run at 225 from the real code, 60 frames a second, the
    /// screen only at 3x: Hello from the device's landing (100), the press at 106 (after the tip),
    /// Allow at 108, the covers at 108.5, the library and every list at 109, the exit, the main
    /// menu. Designer 3's numbers and today's 225 look. Plain made-up covers only.
    @Test(arguments: [FirstMusicFit.designer3, .today])
    func designer3FirstRunFilm(fit: FirstMusicFit) throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let press = 106.0, allow = 108.0
        let env = { (now: Double) in Dependencies(now: { now }, random: { _ in 0 }) }
        var hello = AppState(platform: .phone)
        hello.service = .appleMusic
        _ = reduce(&hello, .libraryWords(.appleMusic), env(99))
        _ = reduce(&hello, .launch, env(100))
        _ = reduce(&hello, .restored(token: 1, ok: false), env(100))
        var pressed = hello
        _ = reduce(&pressed, .select, env(press))
        var music = pressed
        _ = reduce(&music, .authDone(token: music.top.token, ok: true), env(allow))
        let ids = FirstMusicSnapshotTests.ids
        _ = reduce(&music, .firstRunCovers(ids.map { FirstRunAlbum(cover: $0) }), env(allow + 0.5))
        let songs = ids.enumerated().map { Track(id: "t\($0.offset)", title: "Song \($0.offset)", artist: "Artist", duration: 200, coverID: $0.element) }
        _ = reduce(&music, .tracksLoaded(token: music.top.token, playlist: music.albumsList, tracks: songs), env(allow + 1))
        let list = Playlist(id: "focus", name: "Focus", tracks: [], trackCount: 8, coverID: ids.first)
        _ = reduce(&music, .playlistsRefreshed([list]), env(allow + 1))
        _ = reduce(&music, .artTracksRead(token: music.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID, tracks: songs), env(allow + 1))
        _ = reduce(&music, .firstRunMenuCoversLoaded, env(allow + 1))
        let exitAt = try #require(music.firstRun.exitAt)
        var out = music
        _ = reduce(&out, .tick, env(exitAt))
        let end = exitAt + FirstRunFlow.exit + 0.5
        let folder = URL(fileURLWithPath: dir).appendingPathComponent("duo-4x3/designer3/film-\(fit == .today ? "today" : "designer3")")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try AppState.$firstRunFadeOn.withValue(true) {
            var frame = 0
            while true {
                let time = 100 + Double(frame) / 60
                guard time <= end else { break }
                let state = time < press ? hello : time < allow ? pressed : time < exitAt ? music : out
                // One pool a frame: the first film came out empty (clear) from frame 434 on, with
                // ~870 renders in one main-actor turn (suspect: memory held until the turn ends).
                try autoreleasepool {
                    let shot = try designer3Screen(designer3Phone(state, measures: Self.duoFourThree, fit: fit, artwork: FirstMusicSnapshotTests.artwork,
                                                                  time: time), measures: Self.duoFourThree)
                    let png = try #require(shot.representation(using: .png, properties: [:]))
                    // A clear frame is a failed render, never the film.
                    #expect(shot.colorAt(x: shot.pixelsWide / 2, y: shot.pixelsHigh / 2).map { $0.alphaComponent > 0.99 } == true, "frame \(frame) empty")
                    try png.write(to: folder.appendingPathComponent(String(format: "f-%04d.png", frame)))
                }
                frame += 1
            }
        }
        let times = "press \(press - 100) s, allow \(allow - 100) s, all set \((music.firstRun.allSetAt ?? 0) - 100) s, exit \(exitAt - 100) s"
        try times.write(to: folder.appendingPathComponent("times.txt"), atomically: true, encoding: .utf8)
    }

    /// Film (CI only): the song panel at 4:3 on the iPhone body with 20 songs and the playing-song
    /// bar, the selection going down one row at a time to the end (8 frames a step at 60 fps).
    /// `bar` false: the setting's default (no playing-song bar), 6 rows; the scroll bar shows
    /// while the wheel moves (`scrollUntil`), as it does on each step.
    @Test(arguments: [true, false])
    func designer3PanelFilm(bar: Bool) throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let folder = URL(fileURLWithPath: dir).appendingPathComponent("duo-4x3/designer3/film-panel\(bar ? "" : "-nobar")")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let measures = Self.designer3Panel(Self.duoFourThree)
        let shown = bar ? 5 : 6
        var frame = 0
        for sel in 0..<20 {
            let c = PanelCase(name: "film", dark: false, songs: 20, scrolled: false, bar: bar, sel: sel, off: max(0, sel - shown + 1))
            let made = panelState(c, phone: true)
            var state = made.0
            let art = made.1
            if !bar { state.scrollUntil = 999 }  // the wheel moves: the scroll bar shows
            if !bar, sel == 9 {
                try designer3Shot(designer3Phone(state, measures: measures, artwork: art, time: 1), size: Self.duoSize, scale: 3,
                                  "panel-phone43-20-nobar-scrollbar")
            }
            let shot = try designer3Screen(designer3Phone(state, measures: measures, artwork: art, time: 1), measures: measures)
            let png = try #require(shot.representation(using: .png, properties: [:]))
            for _ in 0..<8 {
                try png.write(to: folder.appendingPathComponent(String(format: "f-%04d.png", frame)))
                frame += 1
            }
        }
    }
}
