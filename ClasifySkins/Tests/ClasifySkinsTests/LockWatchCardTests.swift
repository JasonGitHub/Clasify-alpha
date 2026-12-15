import AppKit
import ClasifyCore
import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-339: the lock card on the Apple Watch (`.small`). Its size rule for every watch, the
/// place line, the mark's state, and real-size pictures (1x and 2x) of every spec state for
/// Designer 2's MATCH: `watch-card-<watch>-<state>[-1x].png` in `SNAPSHOT_DIR`.
extension PocketSnapshotTests {
    /// Apple's Smart Stack canvases (points), smallest first.
    static let watchCanvases: [(String, CGSize)] = [
        ("40mm", CGSize(width: 152, height: 69.5)), ("41mm", CGSize(width: 165, height: 72.5)),
        ("42mm", CGSize(width: 176, height: 72.5)), ("44mm", CGSize(width: 173, height: 76.5)),
        ("45mm", CGSize(width: 184, height: 80.5)), ("46mm", CGSize(width: 194, height: 80.5)),
        ("ultra", CGSize(width: 191, height: 81.5)), ("ultra3", CGSize(width: 198, height: 81.5)),
    ]

    /// Under 78 high, the cover, the text, the mark and their tops scale by height / 81.5; the
    /// width always stretches the glass (the edge 5 and the glass 1.5 in from each side).
    @Test func theWatchCardsSizesForEveryWatch() {
        for (name, canvas) in Self.watchCanvases {
            let m = LockWatchCard.Metrics(canvas: canvas)
            let want: CGFloat = canvas.height < 78 ? canvas.height / 81.5 : 1
            #expect(abs(m.scale - want) < 0.0001, "\(name): scale \(m.scale)")
            #expect(m.glass == CGSize(width: canvas.width - 13, height: canvas.height - 13), "\(name): glass")
            #expect(abs(m.cover - 42 * want) < 0.0001, "\(name): cover")
            #expect(abs(m.textLeft - 66 * want) < 0.0001, "\(name): text left")
            #expect(abs(m.titleTop - 8 * want) < 0.0001 && abs(m.artistTop - 26 * want) < 0.0001
                    && abs(m.placeTop - 41 * want) < 0.0001, "\(name): tops")
            #expect(abs(m.markSize.width - 12 * want) < 0.0001 && abs(m.markSize.height - 13.2 * want) < 0.0001,
                    "\(name): mark")
            // The mark stays 9 (scaled) from the glass's right, at the place line's top.
            #expect(abs(m.markCenter.x - (m.glass.width - 9 * want - 6 * want)) < 0.0001, "\(name): mark x")
        }
        // The Ultra is the spec's own canvas.
        let ultra = LockWatchCard.Metrics(canvas: CGSize(width: 191, height: 81.5))
        #expect(ultra.scale == 1 && ultra.glass == CGSize(width: 178, height: 68.5))
    }

    @Test func theWatchCardHidesThePlaceLineOutsideItsList() {
        var content = lockContent()
        #expect(LockWatchCard.place(content) == "3 of 12")
        content.count = 0
        #expect(LockWatchCard.place(content) == nil)
    }

    @Test func theWatchCardsMarkShowsTheState() {
        #expect(LockWatchCard.markIcon(playing: true) == .play)
        #expect(LockWatchCard.markIcon(playing: false) == .pause)
    }

    @discardableResult
    func renderWatch(_ content: LockCardContent, _ watch: String, _ name: String, off: Bool = false) throws -> Snapshot {
        let canvas = try #require(Self.watchCanvases.first { $0.0 == watch }?.1)
        var shot: Snapshot?
        for scale in [2, 1] {
            let card = LockWatchCard(content: content, still: Self.lockAt)
                .frame(width: canvas.width, height: canvas.height)
                .environment(\.isLuminanceReduced, off)
            let renderer = ImageRenderer(content: card)
            renderer.scale = CGFloat(scale)
            let image = try #require(renderer.cgImage)
            #expect(image.width == Int(canvas.width) * scale, "\(name): width")
            let bitmap = NSBitmapImageRep(cgImage: image)
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
               let png = bitmap.representation(using: .png, properties: [:]) {
                let file = "watch-card-\(watch)-\(name)\(scale == 1 ? "-1x" : "").png"
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(file))
            }
            if scale == Snapshot.scale { shot = Snapshot(bitmap: bitmap) }
        }
        return try #require(shot)
    }

    /// The 2x pixel just left of and above a point that falls on a half point: the mark sits on
    /// half points, and its pause bars leave a gap of only about 1 point.
    func at(_ shot: Snapshot, _ x: Double, _ y: Double) -> (r: Int, g: Int, b: Int) {
        let color = shot.bitmap.colorAt(x: Int(x * 2) - 1, y: Int(y * 2) - 1)?.usingColorSpace(.sRGB) ?? .clear
        return (Int(color.redComponent * 255), Int(color.greenComponent * 255), Int(color.blueComponent * 255))
    }

    func isBlue(_ c: (r: Int, g: Int, b: Int)) -> Bool { c.b > c.r + 60 && c.b > 150 }

    /// The MATCH pictures (spec "MATCH pictures needed"), with spot checks on the Ultra: the
    /// body at the corner, the lit glass above the title, the cover, the bar's fill and track,
    /// and the mark: the play triangle covers its center, the pause bars leave it open.
    @Test func theWatchCardInEveryState() throws {
        let busy = try #require(Self.busyCover())
        let cover = try #require(LockCardContent.thumbnail(of: busy))
        // The Ultra's glass starts 6.5 in; the mark's center is 178 - 9 - 6 = 163 in the glass.
        let markX = 6.5 + 163.0, markY = 6.5 + 41 + 6.6
        for playing in [true, false] {
            let name = playing ? "playing" : "paused"
            let shot = try renderWatch(lockContent(playing: playing, cover: cover), "ultra", name)
            #expect(shot.isDark(1, 1), "\(name): body")
            #expect(shot.isLight(112, 9), "\(name): glass")
            let c = shot.rgb(30, 34)
            #expect(c.r > 170 && c.g < 150 && c.b < 120, "\(name): cover \(c)")
            // The bar: 14.5 to 176.5, its middle 6.5 + 68.5 - 6 - 2 = 67; 67 of 222 s is 30 %.
            #expect(shot.isBlue(30, 67), "\(name): bar fill")
            #expect(shot.isLight(150, 67), "\(name): bar track")
            #expect(isBlue(at(shot, markX, markY)) == playing, "\(name): mark center")
            if !playing { #expect(isBlue(at(shot, markX - 3, markY)), "\(name): pause bar") }
        }
        for screen in [ScreenGlass.white, .blue] {
            var content = lockContent(cover: cover)
            content.screen = screen
            let name = "wrist-down-\(screen == .white ? "white" : "blue")"
            let shot = try renderWatch(content, "ultra", name, off: true)
            // Wrist down the glass is dim, and the mark is the flat #1c2232.
            // Read in sRGB, as the lock card's Off test does: the bitmap's own colour space reads
            // these dim greys about 17 levels lighter.
            let glass = try srgbPixel(try #require(shot.bitmap.cgImage), 112 * 2, 9 * 2)
            #expect((50...90).contains(glass.g), "\(name): glass \(glass)")
            let mark = at(shot, markX, markY)
            #expect(mark.b > mark.r + 8 && mark.b < 70, "\(name): mark \(mark)")
        }
        // No cover: the notes placeholder's light blue-grey.
        let notes = try renderWatch(lockContent(), "ultra", "no-cover")
        let n = notes.rgb(18, 20)
        #expect(n.b > n.r && n.b > 150, "no cover: placeholder \(n)")
        try renderWatch(lockContent(title: "A Very Long Song Title That Does Not Fit On One Line", cover: cover), "ultra", "long-title")
        var outside = lockContent(cover: cover)
        outside.count = 0
        try renderWatch(outside, "ultra", "count-0")
        for watch in ["40mm", "45mm"] {
            let shot = try renderWatch(lockContent(cover: cover), watch, "playing")
            #expect(shot.isDark(1, 1), "\(watch): body")
            #expect(shot.isLight(Int(Self.watchCanvases.first { $0.0 == watch }!.1.width) - 40, 9), "\(watch): glass")
        }
    }
}
