import AppKit
import ClasifyCore
import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-351: the lock card on the Apple Watch (`.small`), a plain dark card. Its size rule for
/// every watch, the text block centered on the cover in real font boxes, and real-size pictures
/// (1x and 2x) of every spec state for Designer 2's MATCH: `watch-card-<watch>-<state>[-1x].png`
/// in `SNAPSHOT_DIR`.
extension PocketSnapshotTests {
    /// Apple's Smart Stack canvases (points), smallest first.
    static let watchCanvases: [(String, CGSize)] = [
        ("40mm", CGSize(width: 152, height: 69.5)), ("41mm", CGSize(width: 165, height: 72.5)),
        ("42mm", CGSize(width: 176, height: 72.5)), ("44mm", CGSize(width: 173, height: 76.5)),
        ("45mm", CGSize(width: 184, height: 80.5)), ("46mm", CGSize(width: 194, height: 80.5)),
        ("ultra", CGSize(width: 191, height: 81.5)), ("ultra3", CGSize(width: 198, height: 81.5)),
    ]

    /// Under 78 high, everything scales by height / 81.5; the text gets the extra width.
    @Test func theWatchCardsSizesForEveryWatch() {
        for (name, canvas) in Self.watchCanvases {
            let m = LockWatchCard.Metrics(canvas: canvas)
            let want: CGFloat = canvas.height < 78 ? canvas.height / 81.5 : 1
            #expect(abs(m.scale - want) < 0.0001, "\(name): scale \(m.scale)")
            #expect(abs(m.cover - 50 * want) < 0.0001, "\(name): cover")
            #expect(abs(m.coverOrigin.x - 9 * want) < 0.0001 && abs(m.coverOrigin.y - 9 * want) < 0.0001, "\(name): cover origin")
            #expect(abs(m.reflection - 18 * want) < 0.0001, "\(name): reflection")
            #expect(abs(m.textLeft - 77 * want) < 0.0001 && abs(m.textRight - 7 * want) < 0.0001, "\(name): text sides")
            #expect(abs(m.titleSize - 16 * want) < 0.0001 && abs(m.artistSize - 13 * want) < 0.0001
                    && abs(m.albumSize - 13 * want) < 0.0001, "\(name): sizes")
        }
        #expect(LockWatchCard.Metrics(canvas: CGSize(width: 191, height: 81.5)).scale == 1)
        #expect(LockWatchCard.Metrics.reflectionStrength == 0.35)
    }

    /// The lines stack in real bold Helvetica Neue boxes, and the block's middle is the cover's
    /// middle, with 3 lines and with 2 (no album), on every watch.
    @Test func theWatchCardsTextIsCenteredOnTheCover() {
        // Real boxes: about 1.2 x the size (the mock drew 19 and 16.5).
        let title = LockWatchCard.Metrics.lineHeight(16), small = LockWatchCard.Metrics.lineHeight(13)
        #expect((17.5...20.5).contains(title), "title box \(title)")
        #expect((14.5...17).contains(small), "artist / album box \(small)")
        // For Designer 2 (CLA-351): the measured boxes and the Ultra's tops, in the CI log.
        let ultra = LockWatchCard.Metrics(canvas: CGSize(width: 191, height: 81.5))
        print("CLA-351 watch card: line box 16 = \(title), 13 = \(small); Ultra tops 3 lines \(ultra.tops(album: true)), 2 lines \(ultra.tops(album: false))")
        let font = NSFont(name: "HelveticaNeue-Bold", size: 16)
        #expect(font != nil, "Helvetica Neue Bold is on the Mac")
        for (name, canvas) in Self.watchCanvases {
            let m = LockWatchCard.Metrics(canvas: canvas)
            let middle = m.coverOrigin.y + m.cover / 2
            for album in [true, false] {
                let tops = m.tops(album: album)
                let heights = m.sizes(album: album).map(LockWatchCard.Metrics.lineHeight)
                #expect(tops.count == (album ? 3 : 2), "\(name): lines")
                for i in 1..<tops.count {
                    #expect(abs(tops[i] - (tops[i - 1] + heights[i - 1])) < 0.0001, "\(name): line \(i) stacks")
                }
                let blockMiddle = tops[0] + heights.reduce(0, +) / 2
                #expect(abs(blockMiddle - middle) < 0.25, "\(name) album \(album): block \(blockMiddle) vs cover \(middle)")
            }
        }
    }

    /// The tint behind the card is the gradient's bottom, awake and wrist down.
    @Test func theWatchCardsTintIsItsBottomColor() {
        #expect(LockWatchCard.tint(off: false) == Color(hex: 0x121213))
        #expect(LockWatchCard.tint(off: true) == Color(hex: 0x070708))
    }

    /// A dark cover (#303030 with a lighter band), for the wrist-down picture.
    static func darkCover() -> CGImage? {
        let side = 600
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(srgbRed: 0.19, green: 0.19, blue: 0.19, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.setFillColor(CGColor(srgbRed: 0.35, green: 0.3, blue: 0.45, alpha: 1))
        context.fill(CGRect(x: 0, y: side / 3, width: side, height: side / 6))
        return context.makeImage()
    }

    @discardableResult
    func renderWatch(_ content: LockCardContent, _ watch: String, _ name: String, off: Bool = false) throws -> CGImage {
        let canvas = try #require(Self.watchCanvases.first { $0.0 == watch }?.1)
        var shot: CGImage?
        for scale in [2, 1] {
            let card = LockWatchCard(content: content)
                .frame(width: canvas.width, height: canvas.height)
                .environment(\.isLuminanceReduced, off)
            let renderer = ImageRenderer(content: card)
            renderer.scale = CGFloat(scale)
            let image = try #require(renderer.cgImage)
            #expect(image.width == Int(canvas.width) * scale, "\(name): width")
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
               let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                let file = "watch-card-\(watch)-\(name)\(scale == 1 ? "-1x" : "").png"
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(file))
            }
            if scale == 2 { shot = image }
        }
        return try #require(shot)
    }

    /// The brightest green level in a 2x box (points), read in sRGB.
    func brightest(_ image: CGImage, x: ClosedRange<Int>, y: ClosedRange<Int>) throws -> Int {
        var top = 0
        for px in stride(from: x.lowerBound * 2, through: x.upperBound * 2, by: 1) {
            for py in stride(from: y.lowerBound * 2, through: y.upperBound * 2, by: 2) {
                top = max(top, try srgbPixel(image, px, py).g)
            }
        }
        return top
    }

    /// The MATCH pictures (spec "States to picture"), with spot checks: the background's top,
    /// the cover's middle, and the title's brightest pixel, awake and wrist down.
    @Test func theWatchCardInEveryState() throws {
        let busyImage = try #require(Self.busyCover())
        let darkImage = try #require(Self.darkCover())
        let busy = try #require(LockCardContent.thumbnail(of: busyImage))
        let dark = try #require(LockCardContent.thumbnail(of: darkImage))
        var long = lockContent(title: "A Very Long Song Title That Does Not Fit On One Line", cover: busy)
        long.artist = "An Artist With A Name Far Too Long For The Watch"
        var noAlbum = lockContent(cover: busy)
        noAlbum.album = ""
        for watch in ["ultra", "40mm", "45mm"] {
            let canvas = try #require(Self.watchCanvases.first { $0.0 == watch }?.1)
            let m = LockWatchCard.Metrics(canvas: canvas)
            let titleTop = Int(m.tops(album: true)[0].rounded(.up))
            let titleRows = titleTop...(titleTop + Int(m.titleSize * 0.6))
            let textCols = Int(m.textLeft)...Int(m.textLeft + 40 * m.scale)
            let coverMid = (Int(m.coverOrigin.x + m.cover / 2), Int(m.coverOrigin.y + m.cover / 2))

            let awake = try renderWatch(lockContent(cover: busy), watch, "awake")
            let bg = try srgbPixel(awake, 4, 4)
            #expect((28...40).contains(bg.g) && bg.b >= bg.g, "\(watch) awake: background \(bg)")
            let c = try srgbPixel(awake, coverMid.0 * 2, coverMid.1 * 2)
            #expect(c.r > 170 && c.b < 120, "\(watch) awake: cover \(c)")
            #expect(try brightest(awake, x: textCols, y: titleRows) > 235, "\(watch) awake: white title")

            let down = try renderWatch(lockContent(cover: busy), watch, "wrist-down", off: true)
            let dbg = try srgbPixel(down, 4, 4)
            #expect(dbg.g <= 16, "\(watch) wrist down: background \(dbg)")
            let dc = try srgbPixel(down, coverMid.0 * 2, coverMid.1 * 2)
            #expect((60...110).contains(dc.r), "\(watch) wrist down: cover at 42 % \(dc)")
            let dt = try brightest(down, x: textCols, y: titleRows)
            #expect((110...150).contains(dt), "\(watch) wrist down: title #8e8e93 \(dt)")

            let darkDown = try renderWatch(lockContent(cover: dark), watch, "wrist-down-dark-cover", off: true)
            let ddc = try srgbPixel(darkDown, coverMid.0 * 2, Int(m.coverOrigin.y + m.cover * 0.2) * 2)
            #expect(ddc.g < 40, "\(watch) wrist down, dark cover: \(ddc)")
            try renderWatch(lockContent(cover: dark), watch, "awake-dark-cover")

            let notes = try renderWatch(lockContent(), watch, "no-cover")
            let n = try srgbPixel(notes, Int(m.coverOrigin.x + 6) * 2, Int(m.coverOrigin.y + 6) * 2)
            #expect(n.b > n.r && n.b > 150, "\(watch) no cover: placeholder \(n)")
            if watch == "ultra" {
                // Wrist down the notes placeholder dims to 42 % too (#d5dee8 -> about 90).
                let dimNotes = try renderWatch(lockContent(), watch, "wrist-down-no-cover", off: true)
                let dn = try srgbPixel(dimNotes, Int(m.coverOrigin.x + 6) * 2, Int(m.coverOrigin.y + 6) * 2)
                #expect(dn.b < 120 && dn.b > 60, "wrist down no cover: placeholder at 42 % \(dn)")
            }
            try renderWatch(long, watch, "long")
            try renderWatch(noAlbum, watch, "no-album")
            // Paused draws the same card as playing.
            let paused = try renderWatch(lockContent(playing: false, cover: busy), watch, "paused")
            #expect((paused.dataProvider?.data as Data?) == (awake.dataProvider?.data as Data?), "\(watch): paused = playing")
        }
    }
}
