import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1255 (Jason's BUILD OK 00:24 JST 12-24): the Duo's inner screen has the bar with the progress
/// line, as on a phone on its side, in place of the bar with the ring (spec
/// `duo/line-bar/spec.md`). Numbers are the spec's, in design points of the 951 x 669 layout:
/// bar 600 x 64 at x 175.5, y 572; cover 44 at x 185.5; song line x 241.5, 366 wide, y 584, 20
/// high; progress row x 241.5, 366 wide, y 608, 16 high; keys 44, 4 apart, 10 from the right.
/// The checks read the bar back from a real window (`NSView.cacheDisplay`), as the phone draws it.
/// MATCH pictures (1x and 3x) go to `SNAPSHOT_DIR/duo-inner-bar/duo-line-*`.
@Suite @MainActor struct InnerDuoLineBarTests {
    let bar = InnerBarSnapshotTests()
    var shots: InnerAlbumScreenSnapshotTests { bar.shots }
    static let size = InnerAlbumScreenSnapshotTests.duo
    static let left = 175.5, right = 775.5, top = 572.0, mid = 604.0, cover = 185.5 + 22
    static let words = 241.5, lineEnd = 241.5 + 366
    static let rowMid = 616.0, rowLeft = 241.5, rowRight = 241.5 + 366
    static let keys = [647.5, 695.5, 743.5]
    /// The pause mark's left bar (5.5 to 10.3 of its 24 box, drawn at 25) in the middle key.
    static let pauseBar = 695.5 - 12.5 + 5.5 * 25 / 24 + 0.8

    /// The whole Duo screen's bar, in a real window at 3x, read back.
    func window(_ s: AppState, _ what: String, time: Double? = nil) throws -> NSBitmapImageRep {
        let size = NSSize(width: Self.size.width, height: Self.size.height)
        let view = ZStack(alignment: .topLeading) {
            Color.black
            InnerBar(state: s, measures: .duo)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .environment(\.artwork, InnerAlbumScreenSnapshotTests.art)
        .environment(\.animationTime, time)
        .environment(\.reduceMotionOverride, false)  // the CI Mac has Reduce Motion on (CLA-394)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 3, pixelsHigh: Int(size.height) * 3,
                                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        if let image = rep.cgImage {
            let crop = CGRect(x: (Self.left - 12) * 3, y: (Self.top - 12) * 3, width: 624 * 3, height: 88 * 3)
            if let cut = image.cropping(to: crop) { bar.save(cut, "duo-line-window-\(what)@3x") }
        }
        return rep
    }

    /// The gray at design point (x, y) of a window read-back.
    func gray(_ b: NSBitmapImageRep, _ x: Double, _ y: Double) -> Int {
        guard let c = b.colorAt(x: Int((x * 3).rounded(.down)), y: Int((y * 3).rounded(.down)))?.usingColorSpace(.sRGB) else { return -1 }
        return Int(min(c.redComponent, c.greenComponent, c.blueComponent) * 255)
    }

    func brightest(_ b: NSBitmapImageRep, x: Double, y: Double, w: Double, h: Double) -> Int {
        var most = 0
        for py in stride(from: y, to: y + h, by: 1.0 / 3) {
            for px in stride(from: x, to: x + w, by: 1.0 / 3) { most = max(most, gray(b, px, py)) }
        }
        return most
    }

    func width(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight) -> Double {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        return Double(ceil(NSAttributedString(string: text, attributes: [.font: font]).size().width))
    }

    /// The line's ends: after the time played and 8, to 8 before the time left.
    func line(_ played: String, _ left: String) -> (from: Double, to: Double) {
        (Self.rowLeft + width(played, 12, .medium) + 8, Self.rowRight - width(left, 12, .medium) - 8)
    }

    /// Pictures for the MATCH, the whole screen, 1x and 3x (`InnerBarSnapshotTests.render`).
    @discardableResult
    func pictures(_ s: AppState, _ what: String, fold: Double = 0, time: Double? = nil) throws -> NSBitmapImageRep {
        try bar.render(s, scale: 1, fold: fold, "duo-line-\(what)", time: time)
        return try bar.render(s, fold: fold, "duo-line-\(what)", time: time)
    }

    @Test func theDuoBarIsTheSideBarAt600WideWithOneLineAndTheProgressRow() throws {
        let s = InnerBarSnapshotTests.screen(t: 50, playing: true)  // "Song Five", "Artist Four", 100 s
        let b = try window(s, "playing")
        let picture = try pictures(s, "playing")
        // The glass from x 175.5 to 775.5.
        #expect(gray(b, Self.left + 3, Self.mid) > gray(b, Self.left - 3, Self.mid) + 4, "the bar does not start at 175.5")
        #expect(gray(b, Self.right - 3, Self.mid) > gray(b, Self.right + 3, Self.mid) + 4, "the bar does not end at 775.5")
        // The cover, 44, in the middle of the bar's height.
        let c4 = try bar.flatRaw("c4")
        #expect(shots.near(bar.rgb(picture, Self.cover, Self.mid), c4), "the bar's cover")
        #expect(!shots.near(bar.rgb(picture, 185.5 + 44 + 3, Self.mid), c4, 30), "the cover is wider than 44")
        // Song (white) then artist (66 %) on one line, y 584 to 604.
        let song = width("Song Five", 15, .semibold)
        #expect(brightest(b, x: Self.words, y: 586, w: song, h: 16) > 200, "no song on the line")
        let artist = brightest(b, x: Self.words + song + 8 + 1, y: 588, w: 50, h: 13)
        #expect(artist > 120 && artist < 215, "the artist is not beside the song at 66 %: \(artist)")
        // The progress row: "0:50", the line half played, "-0:50".
        #expect(brightest(b, x: Self.rowLeft, y: 610, w: 20, h: 12) > 120, "no time played")
        #expect(brightest(b, x: Self.rowRight - 22, y: 610, w: 20, h: 12) > 120, "no time left")
        let l = line("0:50", "-0:50"), len = l.to - l.from
        #expect(gray(b, l.from + 0.25 * len, Self.rowMid) > 200, "the played part is not white")
        #expect(gray(b, l.from + 0.75 * len, Self.rowMid) < 150, "the part to play is lit")
        // The keys: pause mark 25, no ring.
        #expect(brightest(b, x: Self.pauseBar, y: Self.mid - 6, w: 3, h: 12) > 200, "no pause mark of 25")
        #expect(gray(b, Self.keys[1], Self.mid) < 150, "the pause mark's middle is lit")
        #expect(gray(b, Self.keys[1] + 20, Self.mid) < 150, "a ring around Play")
        #expect(brightest(b, x: Self.keys[0] - 8, y: Self.mid - 4, w: 16, h: 8) > 200, "no previous key")
        #expect(brightest(b, x: Self.keys[2] - 8, y: Self.mid - 4, w: 16, h: 8) > 200, "no next key")
    }

    @Test func pausedAfterARestartShowsTheSongsPlace() throws {
        let s = InnerBarSnapshotTests.screen(t: 30)
        let b = try window(s, "paused")
        try pictures(s, "paused")
        let l = line("0:30", "-1:10"), len = l.to - l.from
        #expect(gray(b, l.from + 0.2 * len, Self.rowMid) > 200, "the place is not shown")
        #expect(gray(b, l.from + 0.5 * len, Self.rowMid) < 150, "the line is too far")
        #expect(gray(b, Self.keys[1], Self.mid) > 200, "no play mark")
    }

    @Test func nothingPlayedShowsZeroAnEmptyLineAndTheWholeLength() throws {
        let s = InnerBarSnapshotTests.screen()
        let b = try window(s, "nothing-played")
        try pictures(s, "nothing-played")
        let l = line("0:00", "-1:40")
        #expect(gray(b, l.from + 3, Self.rowMid) < 150, "the line is not empty")
        #expect(brightest(b, x: Self.rowRight - 26, y: 610, w: 24, h: 12) > 120, "no time left")
        #expect(gray(b, Self.keys[1], Self.mid) > 200, "no play mark")
    }

    @Test func aMessageTakesTheLineAndTheRowInTheMiddleOfTheBar() throws {
        var s = InnerBarSnapshotTests.screen(t: 50, playing: true)
        s.toast = "Offline Mode On"; s.toastUntil = 200
        let b = try window(s, "message")
        try pictures(s, "message")
        #expect(brightest(b, x: Self.words, y: Self.mid - 6, w: 100, h: 12) > 200, "no message")
        #expect(brightest(b, x: Self.rowLeft, y: 616, w: 40, h: 6) < 110, "the time played still shows")
        #expect(brightest(b, x: 450, y: 614, w: 100, h: 4) < 110, "the line still shows")
        #expect(brightest(b, x: Self.pauseBar, y: Self.mid - 6, w: 3, h: 12) > 200, "the keys went")
    }

    @Test func aLongNameFadesAtItsEndAndScrollsAsOneLine() throws {
        var s = InnerBarSnapshotTests.screen(t: 31, playing: true)
        s.library[0].tracks[4].title = "A Very Long Song Name That Runs On Past The Bar"  // made up: no real names in pictures
        s.library[0].tracks[4].artist = "The Long Name Band"
        let rest = try window(s, "long", time: 0)
        try pictures(s, "long", time: 0)
        // No "…": the last 22 points fade out, and nothing shows past the line's end.
        #expect(brightest(rest, x: Self.lineEnd - 40, y: 586, w: 14, h: 16) > 190, "the words do not reach the fade")
        #expect(brightest(rest, x: Self.lineEnd - 3, y: 586, w: 3, h: 16) < 150, "the end does not fade")
        #expect(brightest(rest, x: Self.lineEnd + 2, y: 586, w: 12, h: 16) < 110, "the line runs past its end")
        // In the move: at 5.5 s it has moved 112 points; the words differ from the rest's.
        let moving = try window(s, "long-moving", time: 5.5)
        try pictures(s, "long-moving", time: 5.5)
        var differ = 0
        for y in stride(from: 586.0, to: 602, by: 1) {
            for x in stride(from: Self.words, to: Self.lineEnd - 22, by: 1) where abs(gray(rest, x, y) - gray(moving, x, y)) > 60 { differ += 1 }
        }
        #expect(differ > 300, "the long line does not move: \(differ)")
    }

    @Test func noCoverOfflineAndTheOpenAlbumHaveTheSameBar() throws {
        var bare = InnerBarSnapshotTests.screen(t: 50, playing: true)
        bare.library[0].tracks[4].coverID = nil
        let b = try window(bare, "no-cover")
        let picture = try pictures(bare, "no-cover")
        #expect(!shots.near(bar.rgb(picture, Self.cover, Self.mid), try bar.flatRaw("c4")), "a cover with no cover ID")
        #expect(brightest(b, x: Self.pauseBar, y: Self.mid - 6, w: 3, h: 12) > 200, "no keys with no cover")
        var offline = InnerBarSnapshotTests.screen(t: 50, playing: true)
        offline.offlineSetting = true
        let o = try window(offline, "offline")
        try pictures(offline, "offline")
        #expect(brightest(o, x: Self.words, y: 586, w: 40, h: 16) > 200, "offline: no song on the line")
        var open = InnerSleeveSnapshotTests.opened()
        open.current = InnerBarSnapshotTests.song; open.t = 40; open.isPlaying = true
        let shot = try pictures(open, "open", fold: 1)
        #expect(bar.brightest(shot, x: Self.pauseBar, y: Self.mid - 6, w: 3, h: 12) > 200, "no bar under the open album")
    }
}
