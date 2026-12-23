import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Skins 4 (#1170, plan part 8): the inner album screen's bottom bar, and Shuffle and Repeat.
/// Pictures for the MATCH go to `SNAPSHOT_DIR/duo-inner-bar/`, each at 1x and 3x: the whole
/// screen and the bar alone (the bar's states: `InnerDuoLineBarTests`, `InnerLineBarSnapshotTests`);
/// the Shuffle and Repeat keys in each state; and the open album with them in
/// its header.
@Suite @MainActor struct InnerBarSnapshotTests {
    let shots = InnerAlbumScreenSnapshotTests()
    static func at(_ t: Double) -> Dependencies { Dependencies(now: { t }, random: { _ in 0 }) }
    static let song = TrackRef(playlist: Playlist.libraryID, track: "t4")

    /// Album 4 in the middle, wide; its song "Song Five" by "Artist Four", 100 s long. `t` and
    /// `playing` set the song that plays; nil: nothing played yet.
    static func screen(t: Double? = nil, playing: Bool = false) -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        s.library[0].tracks[4].title = "Song Five"
        s.library[0].tracks[4].artist = "Artist Four"
        _ = reduce(&s, .screenShape(.wide), at(100))
        _ = reduce(&s, .flowTap(index: 4), at(100))
        if let t { s.current = song; s.t = t; s.isPlaying = playing }
        return s
    }

    /// The frame at the middle album, `scale` x, read back; saved as `duo-inner-bar/<what>@<scale>x.png`
    /// with the bar alone beside it (`<what>-bar@<scale>x.png`).
    @discardableResult
    func render(_ s: AppState, size: CGSize = InnerAlbumScreenSnapshotTests.duo, scale: Int = 3, fold: Double = 0,
                _ what: String, extra: AnyView? = nil, time: Double? = nil, reduceMotion: Bool = false) throws -> NSBitmapImageRep {
        let frame = InnerAlbumFrame(state: s, place: Double(s.innerIndex), size: size, fold: fold, scrolls: false)
        let view = ZStack(alignment: .topLeading) { frame; extra }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .environment(\.artwork, InnerAlbumScreenSnapshotTests.art)
            .environment(\.animationTime, time)
            .environment(\.reduceMotionOverride, reduceMotion)  // the CI Mac has Reduce Motion on (CLA-394)
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(scale)
        let image = try #require(renderer.cgImage, "\(what): no picture")
        save(image, "\(what)@\(scale)x")
        let m = InnerLayout(width: size.width, height: size.height).measures
        let k = CGFloat(scale) * CGFloat(InnerLayout(width: size.width, height: size.height).scale)
        let pad = 12.0
        let crop = CGRect(x: (m.barLeft - pad) * k, y: (m.barTop - pad) * k,
                          width: (m.barWidth + 2 * pad) * k, height: (m.barHeight + 2 * pad) * k).integral
        if let bar = image.cropping(to: crop) { save(bar, "\(what)-bar@\(scale)x") }
        return NSBitmapImageRep(cgImage: image)
    }

    func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let folder = URL(fileURLWithPath: dir).appendingPathComponent("duo-inner-bar")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("\(name).png"))
        }
    }

    /// The color at design point (x, y) of a `scale` x picture.
    func rgb(_ b: NSBitmapImageRep, _ x: Double, _ y: Double, scale: Int = 3) -> (r: Int, g: Int, b: Int) {
        shots.raw(b, x, y, scale: scale)  // CLA-402: the saved bytes (white 48 % is 122, not 140)
    }

    /// A test cover's own color as saved bytes, to compare with `rgb` (CLA-402).
    func flatRaw(_ id: String) throws -> (r: Int, g: Int, b: Int) {
        shots.raw(NSBitmapImageRep(cgImage: try #require(PocketSnapshotTests.flatCover(id))), 32, 32, scale: 1)
    }

    func gray(_ c: (r: Int, g: Int, b: Int)) -> Int { min(c.r, c.g, c.b) }

    /// The brightest gray in a design-point box.
    func brightest(_ b: NSBitmapImageRep, x: Double, y: Double, w: Double, h: Double, scale: Int = 3) -> Int {
        var most = 0
        for py in stride(from: y, to: y + h, by: 1.0 / Double(scale)) {
            for px in stride(from: x, to: x + w, by: 1.0 / Double(scale)) { most = max(most, gray(rgb(b, px, py, scale: scale))) }
        }
        return most
    }

    // The Duo bar's look (the bar with the progress line since #1255) is in
    // `InnerDuoLineBarTests`; the side bar's in `InnerLineBarSnapshotTests`.

    @Test func theKeysActOnTheSongThatPlaysWhateverScreenIsUnder() {
        // Codex on #1214: a plain `.prev` moved a Cover Flow that the outer display keeps.
        var s = Self.screen(t: 50, playing: true)
        #expect(InnerBar.keys(s) == [.transport(.prev), .transport(.playPause), .transport(.next)])
        s.current = nil
        #expect(InnerBar.keys(s) == [.transport(.prev), .barPlay, .transport(.next)])
    }

    // Shuffle and Repeat: the keys alone on black, 1x and 3x. The Shuffle key is x 0 to 44, Repeat
    // 43 to 87; each mark 23 x 20.125 in the middle of its key, at 1.4375 points a drawing unit.
    static let markLeft = (44 - 23) / 2.0, markTop = (44 - 20.125) / 2.0, unit = 1.4375

    func keys(shuffle: Bool, repeat mode: RepeatMode, scale: Int = 3) throws -> NSBitmapImageRep {
        var s = Self.screen()
        s.shuffle = shuffle; s.repeatMode = mode
        let view = InnerMixButtons(state: s).frame(width: 100, height: 44, alignment: .leading).background(Color.black)
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(scale)
        let image = try #require(renderer.cgImage)
        save(image, "keys-shuffle-\(shuffle ? "on" : "off")-repeat-\(mode.rawValue.lowercased())@\(scale)x")
        return NSBitmapImageRep(cgImage: image)
    }

    @Test(arguments: [false, true]) func shuffleIsWhiteWhenOnAnd48PercentWhenOff(on: Bool) throws {
        let b = try keys(shuffle: on, repeat: .off)
        _ = try keys(shuffle: on, repeat: .off, scale: 1)
        let most = brightest(b, x: 0, y: 0, w: 43, h: 44)
        if on { #expect(most > 235, "Shuffle on: \(most)") } else { #expect(most > 100 && most < 140, "Shuffle off: \(most)") }
    }

    @Test(arguments: RepeatMode.allCases) func repeatShowsOffAllAndOne(mode: RepeatMode) throws {
        let b = try keys(shuffle: false, repeat: mode)
        _ = try keys(shuffle: false, repeat: mode, scale: 1)
        let most = brightest(b, x: 45, y: 0, w: 42, h: 44)
        if mode == .off { #expect(most > 100 && most < 140, "Repeat off: \(most)") } else { #expect(most > 235, "Repeat \(mode): \(most)") }
        // The "1" circle (center 3.73, 11, radius 3.7): lit under its digit only in Repeat One.
        let x = 43 + Self.markLeft + 3.73 * Self.unit, y = Self.markTop + 13.6 * Self.unit
        let dot = gray(rgb(b, x, y))
        if mode == .one { #expect(dot > 200, "no circle in Repeat One: \(dot)") } else { #expect(dot < 40, "a circle in Repeat \(mode): \(dot)") }
    }

    /// The Shuffle and Repeat keys on black, drawn by a real window and read back at 3x
    /// (`NSView.cacheDisplay`); saved as `keys-window-repeat-<mode>@3x.png`.
    func windowKeys(repeat mode: RepeatMode) throws -> NSBitmapImageRep {
        var s = Self.screen()
        s.repeatMode = mode
        let size = NSSize(width: 100, height: 44)
        let host = NSHostingView(rootView: InnerMixButtons(state: s).frame(width: 100, height: 44, alignment: .leading).background(Color.black))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 300, pixelsHigh: 132, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        if let image = rep.cgImage { save(image, "keys-window-repeat-\(mode.rawValue.lowercased())@3x") }
        return rep
    }

    @Test func theRepeatOneDiscIsWholeBelowTheMarksBox() throws {
        // #1230 (Jason's screenshot, Designer 2's measure): the disc with the 1 (center 3.73, 11,
        // radius 3.7 in the 16 x 14 drawing) reaches 14.7, below the 14 high box. The mock lets it
        // go below; the mark drew it cut flat at 14.
        // ImageRenderer does not cut a Canvas at its frame (its picture showed the disc whole on
        // main), so this reads the keys back from a real window, as the phone draws them.
        let b = try windowKeys(repeat: .one)
        func lit(_ x: Double, _ y: Double) -> Int {
            let px = Int((x * 3).rounded(.down)), py = Int((y * 3).rounded(.down))
            guard let c = b.colorAt(x: px, y: py)?.usingColorSpace(.sRGB) else { return -1 }
            return Int(min(c.redComponent, c.greenComponent, c.blueComponent) * 255)
        }
        let cx = 43 + Self.markLeft + 3.73 * Self.unit, y = Self.markTop + 14.4 * Self.unit
        // The disc's left part at its middle row, clear of the "1" cut out of it (Codex on #1233).
        let side = lit(cx - 2 * Self.unit, Self.markTop + 11 * Self.unit)
        #expect(side > 200, "the window shows no disc: \(side)")
        #expect(lit(cx, y) > 200, "the disc is cut above 14.4: \(lit(cx, y))")
        // Still a circle there: its half width at 14.4 is 1.46 units, so 2.2 units out is clear.
        #expect(lit(cx - 2.2 * Self.unit, y) < 60 && lit(cx + 2.2 * Self.unit, y) < 60, "not round at the bottom")
        #expect(lit(cx, Self.markTop + 15 * Self.unit) < 60, "the disc reaches past 14.7")
        // MATCH pictures: Repeat One in the open album's header, on the Duo and on a phone on its side.
        var s = InnerSleeveSnapshotTests.opened()
        s.repeatMode = .one
        try render(s, fold: 1, "repeat-one-duo")
        try render(s, size: InnerAlbumScreenSnapshotTests.side, fold: 1, "repeat-one-side")
    }

    @Test func theOpenAlbumWithShuffleAndRepeatOnInTheHeadersPlace() throws {
        // The song page's header holds the keys (mock `#leaf header`: 92 high, padding top 6 and
        // right 22; keys centered at 49).
        var s = InnerSleeveSnapshotTests.opened()
        s.shuffle = true; s.repeatMode = .all
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t4"); s.t = 40; s.isPlaying = true
        let m = InnerMeasures.duo
        let right = m.spine + m.songPage - 22 + 10, top = m.pagesTop + 6 + (92 - 6) / 2 - 22
        let shot = try render(s, fold: 1, "open-shuffle-repeat-on")
        _ = try render(s, scale: 1, fold: 1, "open-shuffle-repeat-on")
        #expect(brightest(shot, x: right - 87, y: top, w: 87, h: 44) > 235, "no keys in the header")
        // The pause mark's left bar in the bar's middle key (x 695.5, y 604; `InnerDuoLineBarTests`).
        #expect(brightest(shot, x: InnerDuoLineBarTests.pauseBar, y: 598, w: 3, h: 12) > 200, "no bar under the open album")
    }
}

extension TrackRef {
    func withList(_ list: String) -> TrackRef { TrackRef(playlist: list, track: track) }
}
