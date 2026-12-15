import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-347 (Jason "ok" 22:48 JST 12-15): on the iPhone, Play or Shuffle Songs with the list not
/// read opens Now Playing at once in its empty form, and the song arrives in place. Real-size
/// pictures (1x and 2x) of the SE and the Pro Max, White and Blue, for Designer 2's MATCH, as
/// `phone-<phone>-cla347-<glass>-<state>[-1x].png` in `SNAPSHOT_DIR`, a frame list of the
/// arrival (`cla347-frames/`), and the overlay of the shapes on the real lines
/// (`cla347-overlay-<phone>-<glass>.txt`).
extension PocketSnapshotTests {
    static let helloList = "applemusic:playlist:hello"

    /// The phone library with a list whose lines all start with a letter or digit with a flat
    /// top on the capital height and a flat bottom on the baseline ("Hello", "Eno", "Hello Mix",
    /// "1 of 3", "1:19", "-2:01"), so the pixel check measures the capital box exactly.
    func helloState() -> AppState {
        var s = phoneLibrary()
        let album = Album(id: "applemusic:album:9", name: "Hello Mix", artist: "Eno")
        s.library.append(Playlist(id: Self.helloList, name: "Hello Mix", tracks: (0..<3).map { i in
            Track(id: "h\(i)", title: i == 0 ? "Hello" : "Hello \(i)", artist: "Eno", duration: 200, coverID: "c\(i)", album: album)
        }))
        s.loadedTracks.insert(Self.helloList)
        s.current = TrackRef(playlist: Self.helloList, track: "h0")
        s.isPlaying = true
        s.t = 79
        return s
    }

    /// The empty Now Playing over the main menu; `older`: an older song still plays under it.
    func emptyNow(older: Bool) -> AppState {
        var s = helloState()
        s.stack = [Frame(screen: .main), Frame(screen: .nowLoading(list: Self.helloList), loading: true)]
        if !older { s.current = nil; s.isPlaying = false }
        return s
    }

    /// The song filled it: Now Playing on the same place.
    func filledNow() -> AppState {
        var s = helloState()
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        return s
    }

    @Test func thePlayMarkFollowsThePlayerOnTheEmptyNowPlaying() {
        // The mark follows the player, as built: an older song that plays shows it; none, no mark.
        #expect(Labels.playMark(in: emptyNow(older: true)) == .playing)
        #expect(Labels.playMark(in: emptyNow(older: false)) == nil)
        #expect(Labels.playMark(in: filledNow()) == .playing)
        #expect(Labels.title(.nowLoading(list: Self.helloList), in: emptyNow(older: false)) == "Now Playing")
        // The four lines 40 ms apart, 0.2 s each; the empty cover and the sweep in 0.3 s.
        #expect(abs(PocketNowPlaying.arrivalLength - 0.32) < 1e-9)
    }

    /// The pictures for the MATCH, and the pixel check: at 2x, on the SE and the Pro Max, White
    /// and Blue, each of the four line shapes and the two time shapes has its top and bottom
    /// within 1 pixel of its real line's capital letters' top and baseline (each edge taken
    /// where its row is half covered); no dark text pixel
    /// shows on the empty form (no "Loading…", no "0:00"); the older song's words do not show.
    @Test func playOpensTheEmptyNowPlayingPicturesForTheMatch() throws {
        let m = PocketMeasures.phone
        for name in ["se", "pro-max"] {
            let phone = try #require(Self.phones.first { $0.name == name })
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: m.screenHeight)
            for glass in [ScreenGlass.white, .blue] {
                let glassName = glass == .white ? "white" : "blue"
                @discardableResult func shot(_ state: AppState, _ file: String, time: Double, age: Double?, scale: Int, save: Bool = true) throws -> NSBitmapImageRep {
                    var s = state
                    s.screenGlass = glass
                    return try renderLoading(s, phone, file, time: time, age: age, scale: scale, save: save)
                }
                for scale in [2, 1] {
                    let file = { (state: String) in "phone-\(name)-cla347-\(glassName)-\(state)\(scale == 1 ? "-1x" : "").png" }
                    var menu = helloState()
                    menu.current = nil; menu.isPlaying = false
                    menu.top.sel = 5  // Shuffle Songs
                    try shot(menu, file("menu"), time: 0.75, age: nil, scale: scale)
                    // The sweep at the middle of its pass (0.75 s of 1.5 s).
                    try shot(emptyNow(older: false), file("empty"), time: 0.75, age: nil, scale: scale)
                    try shot(emptyNow(older: true), file("empty-older-song-plays"), time: 0.75, age: nil, scale: scale)
                    try shot(filledNow(), file("mid"), time: 0.87, age: 0.12, scale: scale)
                    try shot(filledNow(), file("loaded"), time: 1, age: nil, scale: scale)
                }
                // At 2x, the sweep at its pass's start (its band is off the screen).
                let empty = try shot(emptyNow(older: false), "", time: 0, age: nil, scale: 2, save: false)
                let older = try shot(emptyNow(older: true), "", time: 0, age: nil, scale: 2, save: false)
                let read = try shot(filledNow(), "", time: 0, age: nil, scale: 2, save: false)
                func rgb(_ b: NSBitmapImageRep, _ x: Int, _ y: Int) -> (Int, Int, Int) {
                    let c = b.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .clear
                    return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
                }
                func sum(_ b: NSBitmapImageRep, _ x: Int, _ y: Int) -> Int { let c = rgb(b, x, y); return c.0 + c.1 + c.2 }
                // Screen units (from the screen's top left) to 2x pixels.
                func px(x: CGFloat) -> Int { Int(((look.screen.minX + x * look.scale) * 2).rounded()) }
                func py(y: CGFloat) -> Int { Int(((look.screen.minY + y * look.scale) * 2).rounded()) }
                let left = m.nowTextLeft
                // The bottom row's places (`barRow`): the elapsed time from 21, the remaining time's right end.
                let timeRight: CGFloat = PocketNowPlaying.barLeft + PocketNowPlaying.barWidth + 38.4
                let rowBottom: CGFloat = m.screenHeight - 13.6 - m.nowRowLift
                let bottomRows: (CGFloat, CGFloat) = (rowBottom - 25, rowBottom + 3)
                // name, the rows (units), the shape's middle, a place on the glass beside it, the
                // first (or last) letter's columns.
                typealias Place = (name: String, rows: (CGFloat, CGFloat), middle: CGFloat, beside: CGFloat, letter: (CGFloat, CGFloat))
                var places: [Place] = []
                let names = ["title", "artist", "album", "count"]
                for i in 0..<4 {
                    let size: CGFloat = i == 0 ? 15.1 : 11.7
                    let top: CGFloat = 19 + m.nowTextTops[i]
                    let rows: (CGFloat, CGFloat) = (top - 3, top + size + 3)
                    let beside: CGFloat = left + 1 + PocketNowPlaying.lineShapes[i] + 6
                    places.append((names[i], rows, left + 11, beside, (left, left + 5)))
                }
                let elapsedBeside: CGFloat = 21 + PocketNowPlaying.timeShapes.0 + 6
                places.append(("elapsed", bottomRows, 32, elapsedBeside, (21, 26)))
                places.append(("remaining", bottomRows, timeRight - 13, timeRight + 6, (timeRight - 5, timeRight)))
                var lines = ["line | shape top, bottom (px) | capitals top, baseline (px)"]
                for (line, rows, middle, beside, letter) in places {
                    let ys = py(y: rows.0)..<py(y: rows.1)
                    // An edge is where a row is half covered, for the shape and the text alike: a
                    // shape row differs from the glass beside it by at least half its fullest row;
                    // a text row is at least half as dark as its darkest row.
                    let shapeOff = ys.map { y in abs(sum(empty, px(x: middle), y) - sum(empty, px(x: beside), y)) }
                    let shapeFull = shapeOff.max() ?? 0
                    let shapeRows = ys.filter { y in 2 * shapeOff[y - ys.lowerBound] >= shapeFull && shapeFull > 6 }
                    let columns = px(x: letter.0)...px(x: letter.1)
                    let ink = ys.map { y in sum(read, px(x: beside), y) - (columns.map { sum(read, $0, y) }.min() ?? 0) }
                    let inkFull = ink.max() ?? 0
                    let textRows = ys.filter { y in 2 * ink[y - ys.lowerBound] >= inkFull && inkFull > 300 }
                    let shape = try #require(shapeRows.first.flatMap { a in shapeRows.last.map { (a, $0) } }, "\(name) \(glassName) \(line): no shape")
                    let text = try #require(textRows.first.flatMap { a in textRows.last.map { (a, $0) } }, "\(name) \(glassName) \(line): no text")
                    lines.append("\(line) | \(shape.0), \(shape.1) | \(text.0), \(text.1)")
                    #expect(abs(shape.0 - text.0) <= 1 && abs(shape.1 - text.1) <= 1,
                            "\(name) \(glassName) \(line): shape rows \(shape), capital rows \(text)")
                    // No text on the empty form, also with an older song playing under it.
                    for b in [empty, older] {
                        #expect(!ys.contains { y in (px(x: letter.0)...px(x: letter.1)).contains { sum(b, $0, y) < 383 } },
                                "\(name) \(glassName) \(line): text on the empty form")
                    }
                }
                if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
                    try lines.joined(separator: "\n").write(to: URL(fileURLWithPath: dir).appendingPathComponent(
                        "cla347-overlay-\(name)-\(glassName).txt"), atomically: true, encoding: .utf8)
                }
            }
        }
    }

    /// The arrival, frame by frame (Pro Max, White, 2x): `cla347-frames/age-<ms>.png` at 0,
    /// 40, 80, 120, 160, 200, 240, 280 and 320 ms after the song came.
    @Test func theSongArrivesFrameByFrame() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        for ms in stride(from: 0, through: 320, by: 40) {
            let age = Double(ms) / 1000
            var s = filledNow()
            s.screenGlass = .white
            try renderLoading(s, phone, "cla347-frames/age-\(String(format: "%03d", ms)).png",
                              time: 0.75 + age, age: age, scale: 2)
        }
    }
}

extension PocketSnapshotTests {
    /// CLA-347: on the iPhone every Now Playing draws inside `LoadClock`, also when no load ran.
    /// That must not change the built screen: in each state (playing, a long title while it
    /// scrolls, paused, the volume bar, scrubbing, the shuffle slider, the audio quality mark),
    /// the iPhone's Now Playing is pixel-equal to the built drawing (its cover part under its
    /// other part, the two parts Cover Flow's flight draws, which do not use `LoadClock`).
    @Test func theBuiltNowPlayingIsUnchangedOnThePhone() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let m = PocketMeasures.phone
        func render(_ view: some View, time: Double) throws -> NSBitmapImageRep {
            let sized = view
                .environment(\.pocketMeasures, m)
                .environment(\.artwork, Artwork { _ in cover })
                .environment(\.animationTime, time)
                .frame(width: Pocket.screenWidth, height: m.screenHeight - 19)
                .background(Color.white)
            let renderer = ImageRenderer(content: sized)
            renderer.scale = 2
            return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        }
        var base = filledNow()
        base.isPlaying = true
        var cases: [(String, AppState, Double)] = [("playing", base, 1)]
        var long = base
        long.library[long.library.count - 1].tracks[0].title = "Hello, a very long title that is wider than its room"
        cases.append(("long title, scrolling", long, 4))
        var paused = base
        paused.isPlaying = false
        cases.append(("paused", paused, 1))
        var volume = base
        volume.nowMode = .volume; volume.overlayUntil = 10
        cases.append(("volume", volume, 1))
        var scrub = base
        scrub.nowMode = .scrub
        cases.append(("scrub", scrub, 1))
        var slider = base
        slider.nowMode = .shuffle; slider.overlayUntil = 10
        cases.append(("shuffle slider", slider, 1))
        var badge = base
        badge.audioQuality = true; badge.audioReport = AudioBadgeReport(.lossless, track: "h0")
        cases.append(("audio badge", badge, 1))
        for (name, state, time) in cases {
            #expect(state.features.playOpensNow)
            let phone = try render(PocketNowPlaying(state: state, input: { _ in }), time: time)
            let built = try render(ZStack {
                PocketNowPlaying(state: state, input: { _ in }, part: .cover)
                PocketNowPlaying(state: state, input: { _ in }, part: .extras)
            }, time: time)
            #expect(phone.tiffRepresentation == built.tiffRepresentation, "\(name): the phone's Now Playing differs from the built one")
        }
    }
}
