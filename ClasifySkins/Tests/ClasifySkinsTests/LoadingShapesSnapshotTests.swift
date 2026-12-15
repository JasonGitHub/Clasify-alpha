import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-337 (Jason 17:01 JST 12-15): on the iPhone, a list and the song panel show row shapes
/// with a light sweep while they load, and the rows arrive top to bottom. Real-size pictures
/// (1x and 2x) of the SE and the Pro Max for Designer 2's MATCH, as
/// `phone-<phone>-cla337-<place>-<state>.png` (2x) and `...-1x.png` in `SNAPSHOT_DIR`, and a
/// frame list of the Songs arrival (`cla337-frames/`).
extension PocketSnapshotTests {
    /// Draws `state` on `phone` at `scale`, with the sweep at `time` and, when the load ended,
    /// the arrival `age` seconds after its end. Saves it when `SNAPSHOT_DIR` is set.
    @discardableResult
    func renderLoading(_ state: AppState, _ phone: Phone, _ file: String, time: Double, age: Double?,
                       scale: Int, save: Bool = true) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.animationTime, time)
            .environment(\.loadEndAge, age)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(scale)
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if save, let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            let url = URL(fileURLWithPath: dir).appendingPathComponent(file)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png.write(to: url)
        }
        return bitmap
    }

    /// The three places, each loading (`true`) or read.
    func loadingPlaces() -> [(name: String, state: (Bool) -> AppState)] {
        let lib = phoneLibrary()
        func on(_ screens: [Screen]) -> (Bool) -> AppState {
            { loading in
                var s = lib
                s.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
                s.top.loading = loading
                return s
            }
        }
        return [
            ("songs", on([.tracks(playlist: Playlist.likedSongsID)])),
            ("playlists", on([.playlists])),
            ("panel", on([.coverFlow, .albumPanel(album: "applemusic:album:2")])),
            ("coverflow", on([.coverFlow])),
        ]
    }

    @Test func aLoadingListDrawsShapesOnlyOnThePhone() {
        let phone = phoneLibrary()
        for screen in [Screen.tracks(playlist: "p"), .albums, .playlists, .artists] {
            #expect(PocketList.drawsShapes(Frame(screen: screen, loading: true), in: phone), "\(screen)")
            // An error, or a list that is there: no shapes.
            var error = Frame(screen: screen, loading: true)
            error.error = true
            #expect(!PocketList.drawsShapes(error, in: phone) && !PocketList.drawsShapes(Frame(screen: screen), in: phone))
            // The Mac keeps "Loading…" with the spinner.
            let mac = sampleState()
            #expect(!PocketList.drawsShapes(Frame(screen: screen, loading: true), in: mac))
            #expect(Labels.message(for: Frame(screen: screen, loading: true), in: mac)?.title == "Loading…")
        }
        #expect(!PocketList.drawsShapes(Frame(screen: .settings, loading: true), in: phone))
        // The song panel: shapes on the phone, the message on the Mac.
        var panel = phone
        panel.stack = [Frame(screen: .main), Frame(screen: .coverFlow), Frame(screen: .albumPanel(album: "applemusic:album:2"), loading: true)]
        let shown = AlbumPanel.Shown(panel)
        #expect(shown?.loading == true && shown?.message == nil)
        var mac = sampleState()
        mac.stack = [Frame(screen: .main), Frame(screen: .coverFlow), Frame(screen: .albumPanel(album: "spotify:album:c"), loading: true)]
        #expect(AlbumPanel.Shown(mac)?.loading == nil && AlbumPanel.Shown(mac)?.message?.title == "Loading…")
    }

    /// CLA-337 part B: Cover Flow draws empty covers in place of "Loading…" on the phone only.
    @Test func aLoadingCoverFlowDrawsEmptyCoversOnlyOnThePhone() {
        let phone = phoneLibrary()
        let loading = Frame(screen: .coverFlow, loading: true)
        #expect(PocketCoverFlow.drawsEmptyCovers(loading, in: phone))
        var error = loading
        error.error = true
        #expect(!PocketCoverFlow.drawsEmptyCovers(error, in: phone))
        #expect(!PocketCoverFlow.drawsEmptyCovers(Frame(screen: .coverFlow), in: phone))
        #expect(!PocketCoverFlow.drawsEmptyCovers(Frame(screen: .albums, loading: true), in: phone))
        let mac = sampleState()
        #expect(!PocketCoverFlow.drawsEmptyCovers(loading, in: mac))
    }

    /// CLA-343: on the phone the strip's key changes when Cover Flow's load ends (so the strip
    /// is built new on its album, with no run from the first album), and with nothing else: not
    /// with the selected album, not with the list (a list change that keeps the middle). The
    /// Mac's key never changes.
    @Test func theStripIsBuiltNewWhenTheLoadEnds() {
        let phone = phoneLibrary()
        let loading = Frame(screen: .coverFlow, loading: true)
        var read = Frame(screen: .coverFlow)
        #expect(PocketCoverFlow.stripKey(loading, in: phone) != PocketCoverFlow.stripKey(read, in: phone))
        let before = PocketCoverFlow.stripKey(read, in: phone)
        read.sel = 5
        var kept = phone
        kept.coverFlowAlbum = "applemusic:album:2"  // the middle kept across a list change
        #expect(PocketCoverFlow.stripKey(read, in: phone) == before)
        #expect(PocketCoverFlow.stripKey(read, in: kept) == before)
        let mac = sampleState()
        #expect(PocketCoverFlow.stripKey(loading, in: mac) == PocketCoverFlow.stripKey(Frame(screen: .coverFlow), in: mac))
    }

    @Test func theRowsArriveTopToBottom() {
        #expect(LoadArrival.row(0, since: nil) == 1)  // no arrival: the rows show at once
        #expect(LoadArrival.row(0, since: 0) == 0 && abs(LoadArrival.row(0, since: 0.1) - 0.5) < 1e-9)
        #expect(LoadArrival.row(0, since: 0.2) == 1)
        #expect(LoadArrival.row(5, since: 0.2) == 0 && LoadArrival.row(5, since: 0.4) == 1)  // 40 ms a row
        #expect(abs(LoadArrival.covers(since: 0.15) - 0.5) < 1e-9 && LoadArrival.covers(since: 0.3) == 1)
        #expect(LoadArrival.sweep(loading: true, since: nil) == 1 && LoadArrival.sweep(loading: false, since: nil) == 0)
        #expect(abs(LoadArrival.sweep(loading: false, since: 0.15) - 0.5) < 1e-9)
        #expect(abs(LoadArrival.phase(at: 0.75) - 0.5) < 1e-9 && abs(LoadArrival.phase(at: 2.25) - 0.5) < 1e-9)
        #expect(!LoadArrival.done(since: 0.35, rows: 6) && LoadArrival.done(since: 0.4, rows: 6))
        #expect(ShapeWidths.twoLine(6) == ShapeWidths.twoLine(0) && ShapeWidths.oneLine(7) == 96)
        // The 100° line through a 3:1 box runs left to right, a little down.
        let line = LoadingSweep.points(angle: 100, size: CGSize(width: 900, height: 200))
        #expect(line.start.x < 0.5 && line.end.x > 0.5 && line.start.y < line.end.y)
    }

    /// The shapes while loading, the arrival, and the rows; and a list read before shows its
    /// rows at once, with no shapes (no flash on a normal open).
    @Test func loadingShapesPicturesForTheMatch() throws {
        let shape = (r: 0xcf, g: 0xd8, b: 0xe2)
        for name in ["se", "pro-max"] {
            let phone = try #require(Self.phones.first { $0.name == name })
            let m = PocketMeasures.phone
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: m.screenHeight)
            func px(_ bitmap: NSBitmapImageRep, _ x: CGFloat, _ y: CGFloat, scale: Int) -> (Int, Int, Int) {
                let c = bitmap.colorAt(x: Int(((look.screen.minX + x * look.scale) * CGFloat(scale)).rounded()),
                                       y: Int(((look.screen.minY + y * look.scale) * CGFloat(scale)).rounded()))?
                    .usingColorSpace(.sRGB) ?? .clear
                return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
            }
            // The screen's gloss lies over the bars and lightens them a little (about 8 levels
            // here); the glass is about 25 levels lighter (233, 240, 245), so 12 tells them apart.
            func isShape(_ c: (Int, Int, Int)) -> Bool {
                abs(c.0 - shape.r) <= 12 && abs(c.1 - shape.g) <= 12 && abs(c.2 - shape.b) <= 12
            }
            for place in loadingPlaces() {
                for scale in [2, 1] {
                    let suffix = scale == 1 ? "-1x" : ""
                    let file = { (state: String) in "phone-\(name)-cla337-\(place.name)-\(state)\(suffix).png" }
                    // The sweep at the middle of its pass (0.75 s of 1.5 s).
                    try renderLoading(place.state(true), phone, file("loading"), time: 0.75, age: nil, scale: scale)
                    try renderLoading(place.state(false), phone, file("mid"), time: 0.87, age: 0.12, scale: scale)
                    let read = try renderLoading(place.state(false), phone, file("loaded"), time: 1, age: nil, scale: scale)
                    guard place.name == "songs", scale == 2 else { continue }
                    // Row 2's first bar (84 wide, from 9): the shape while loading, and at 70 units in
                    // (past the song's title) the glass when the list was read before.
                    let row = (m.screenHeight - 19) / CGFloat(phoneLibrary().features.twoLineRows)
                    let y = 19 + row * 2 + (row - 23) / 2 + 4.5
                    // (Checked at the pass's start, when the sweep's band is off the screen.)
                    let loading = try renderLoading(place.state(true), phone, "", time: 0, age: nil, scale: scale, save: false)
                    #expect(isShape(px(loading, 20, y, scale: 2)), "\(name): row 2's shape \(px(loading, 20, y, scale: 2))")
                    #expect(!isShape(px(read, 70, y, scale: 2)), "\(name): a list read before shows no shape")
                }
            }
        }
    }

    /// CLA-349: Cover Flow loads with two line shapes at the names' place and no "Loading…".
    /// Pictures for the MATCH: SE and Pro Max, White and Blue, 2x and 1x, loading, mid and
    /// read, as `phone-<phone>-cla349-coverflow-<glass>-<state>[-1x].png`; the read pictures
    /// show "Dark Side / Artist 3" (no letter below the baseline). At 2x, in the rendered
    /// pixels, each shape's top and bottom lie within 1 pixel of its real line's capital
    /// letters' top and baseline, and no dark text pixel lies in the name block while loading.
    /// The overlay of the two pictures is `cla349-overlay-<phone>-<glass>.txt`.
    @Test func coverFlowLoadsWithNameShapes() throws {
        let m = PocketMeasures.phone
        for name in ["se", "pro-max"] {
            let phone = try #require(Self.phones.first { $0.name == name })
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: m.screenHeight)
            let flow = try #require(loadingPlaces().first { $0.name == "coverflow" })
            for glass in [ScreenGlass.white, .blue] {
                let glassName = glass == .white ? "white" : "blue"
                var shots: [String: NSBitmapImageRep] = [:]
                for scale in [2, 1] {
                    for state in ["loading", "mid", "loaded"] {
                        var s = flow.state(state == "loading")
                        s.screenGlass = glass
                        if state != "loading" { s.top.sel = 3 }  // "Dark Side / Artist 3"
                        let file = "phone-\(name)-cla349-coverflow-\(glassName)-\(state)\(scale == 1 ? "-1x" : "").png"
                        let time = state == "loading" ? 0.0 : state == "mid" ? 0.12 : 1
                        let bitmap = try renderLoading(s, phone, file, time: time, age: state == "mid" ? 0.12 : nil, scale: scale)
                        if scale == 2 { shots[state] = bitmap }
                    }
                }
                let loading = try #require(shots["loading"]), read = try #require(shots["loaded"])
                // Pixel rows (2x) of the name block: from the block's top, two 17 unit lines.
                let k = look.scale * 2
                let block = (look.screen.minY + (19 + m.flowTop + m.flowSide + 20) * look.scale) * 2
                let cx = Int(look.screen.midX * 2)
                func rgb(_ b: NSBitmapImageRep, _ x: Int, _ y: Int) -> (Int, Int, Int) {
                    let c = b.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .clear
                    return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
                }
                func sum(_ b: NSBitmapImageRep, _ x: Int, _ y: Int) -> Int { let c = rgb(b, x, y); return c.0 + c.1 + c.2 }
                func dist(_ a: (Int, Int, Int), _ b: (Int, Int, Int)) -> Int {
                    (a.0 - b.0) * (a.0 - b.0) + (a.1 - b.1) * (a.1 - b.1) + (a.2 - b.2) * (a.2 - b.2)
                }
                var lines: [String] = ["line | shape top, bottom (px) | capitals top, baseline (px)"]
                for (i, width) in [(0, LoadingNames.albumWidth), (1, LoadingNames.artistWidth)] {
                    let y0 = Int(block + CGFloat(i) * 17 * k), y1 = Int(block + CGFloat(i + 1) * 17 * k)
                    // A shape row: the middle pixel differs from the glass just left of the shape
                    // (8 units out) by more than a few levels. (On Blue the artist shape is only
                    // about 10 levels off the glass; an edge row half covered stays under this.)
                    let outside = cx - Int((width / 2 + 8) * k)
                    let shapeRows = (y0..<y1).filter { y in dist(rgb(loading, cx, y), rgb(loading, outside, y)) > 40 }
                    // A text row: a pixel mostly covered by the dark text (under 100 of 255), across
                    // the middle; a row only touched by the letters' soft edge does not count.
                    let textRows = (y0..<y1).filter { y in
                        stride(from: cx - Int(100 * k), to: cx + Int(100 * k), by: 1).contains { sum(read, $0, y) < 300 }
                    }
                    let shape = try #require(shapeRows.first.flatMap { a in shapeRows.last.map { (a, $0) } }, "\(name) \(glassName) line \(i): no shape")
                    let text = try #require(textRows.first.flatMap { a in textRows.last.map { (a, $0) } }, "\(name) \(glassName) line \(i): no text")
                    lines.append("\(i == 0 ? "album" : "artist") | \(shape.0), \(shape.1) | \(text.0), \(text.1)")
                    #expect(abs(shape.0 - text.0) <= 1 && abs(shape.1 - text.1) <= 1,
                            "\(name) \(glassName) line \(i): shape rows \(shape), capital rows \(text)")
                    // No "Loading…": no dark pixel in the line while loading.
                    #expect(!(y0..<y1).contains { y in
                        stride(from: cx - Int(100 * k), to: cx + Int(100 * k), by: 1).contains { sum(loading, $0, y) < 383 }
                    }, "\(name) \(glassName) line \(i): text while loading")
                }
                if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
                    try lines.joined(separator: "\n").write(to: URL(fileURLWithPath: dir).appendingPathComponent(
                        "cla349-overlay-\(name)-\(glassName).txt"), atomically: true, encoding: .utf8)
                }
            }
        }
    }

    /// The White screen (the phone's default, Jason's): Pro Max, 2x and 1x, Songs loading and
    /// mid, the song panel loading, and Cover Flow loading, mid and read, as
    /// `phone-pro-max-cla337-white-<place>-<state>[-1x].png`.
    @Test func loadingShapesOnTheWhiteScreen() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        let wanted = ["songs": ["loading", "mid"], "panel": ["loading"], "coverflow": ["loading", "mid", "loaded"]]
        var count = 0
        for place in loadingPlaces() {
            for state in wanted[place.name] ?? [] {
                for scale in [2, 1] {
                    var s = place.state(state == "loading")
                    s.screenGlass = .white
                    let time = state == "loading" ? 0.75 : state == "mid" ? 0.87 : 1
                    let age: Double? = state == "mid" ? 0.12 : nil
                    try renderLoading(s, phone, "phone-pro-max-cla337-white-\(place.name)-\(state)\(scale == 1 ? "-1x" : "").png",
                                      time: time, age: age, scale: scale)
                    count += 1
                }
            }
        }
        #expect(count == 12)
    }

    /// The Songs arrival frame by frame on the Pro Max (1x): from 0.1 s before the load ends to
    /// 0.5 s after, every 1/60 s, with each row's and the sweep's opacity in `frames.txt`.
    @Test func loadingShapesFrameList() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        let songs = try #require(loadingPlaces().first { $0.name == "songs" })
        let rows = phoneLibrary().features.twoLineRows
        var lines = ["t (s after the load ended) | sweep | real rows 0...\(rows - 1) (shapes = 1 - each)"]
        for k in 0...36 {
            let t = -0.1 + Double(k) / 60
            let loading = t < 0
            try renderLoading(songs.state(loading), phone, String(format: "cla337-frames/songs-%02d.png", k),
                              time: 10 + t, age: loading ? nil : t, scale: 1)
            let age: Double? = loading ? nil : t
            let real = (0..<rows).map { loading ? 0 : LoadArrival.row($0, since: age) }
            lines.append(String(format: "%+.3f | %.2f | ", t, LoadArrival.sweep(loading: loading, since: age))
                + real.map { String(format: "%.2f", $0) }.joined(separator: " "))
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try lines.joined(separator: "\n").write(
                to: URL(fileURLWithPath: dir).appendingPathComponent("cla337-frames/frames.txt"), atomically: true, encoding: .utf8)
        }
        #expect(lines.count == 38)
    }

    /// The song panel opened on the playing song before its album was read (CLA-257): the
    /// shapes' bar is on row 0 while it loads, and the read selects the song's row (4 here), so
    /// the bar crossfades there as the rows arrive. Frames on the Pro Max (1x), as above.
    @Test func loadingShapesPanelOnThePlayingSongFrameList() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        let panel = try #require(loadingPlaces().first { $0.name == "panel" })
        var lines = ["t (s after the load ended) | sweep | real rows 0...8 | selected row"]
        for k in 0...36 {
            let t = -0.1 + Double(k) / 60
            let loading = t < 0
            var s = panel.state(loading)
            if !loading { s.top.sel = 4 }  // as `finishLoad` selects the playing song
            try renderLoading(s, phone, String(format: "cla337-frames/panel-song-%02d.png", k),
                              time: 10 + t, age: loading ? nil : t, scale: 1)
            let age: Double? = loading ? nil : t
            let real = (0..<9).map { loading ? 0 : LoadArrival.row($0, since: age) }
            lines.append(String(format: "%+.3f | %.2f | ", t, LoadArrival.sweep(loading: loading, since: age))
                + real.map { String(format: "%.2f", $0) }.joined(separator: " ") + " | \(s.top.sel)")
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try lines.joined(separator: "\n").write(
                to: URL(fileURLWithPath: dir).appendingPathComponent("cla337-frames/panel-song.txt"), atomically: true, encoding: .utf8)
        }
        #expect(lines.count == 38)
    }

    /// Cover Flow's arrival frame by frame on the Pro Max (1x), on the White screen, as above: the empty covers fade
    /// out over the real ones in 0.3 s, with the sweep. Opacities in `coverflow.txt`.
    @Test func loadingCoverFlowFrameList() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        let flow = try #require(loadingPlaces().first { $0.name == "coverflow" })
        var lines = ["t (s after the load ended) | sweep | real covers | empty covers"]
        for k in 0...30 {
            let t = -0.1 + Double(k) / 60
            let loading = t < 0
            var s = flow.state(loading)
            s.screenGlass = .white  // Jason's screen (the phone's default)
            // CLA-343: as `placeCoverFlow`, the load's end moves the middle off album 0 (the
            // loading frame's), here to album 3: the frames after it show album 3 at once.
            if !loading { s.top.sel = min(3, s.coverFlowAlbums.count - 1) }
            try renderLoading(s, phone, String(format: "cla337-frames/coverflow-%02d.png", k),
                              time: 10 + t, age: loading ? nil : t, scale: 1)
            let age: Double? = loading ? nil : t
            let real = loading ? 0 : LoadArrival.covers(since: age)
            lines.append(String(format: "%+.3f | %.2f | %.2f | %.2f", t, LoadArrival.sweep(loading: loading, since: age), real, 1 - real))
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try lines.joined(separator: "\n").write(
                to: URL(fileURLWithPath: dir).appendingPathComponent("cla337-frames/coverflow.txt"), atomically: true, encoding: .utf8)
        }
        #expect(lines.count == 32)
    }
}
