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


}

extension TrackRef {
    func withList(_ list: String) -> TrackRef { TrackRef(playlist: list, track: track) }
}
