import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Jason 13:44 JST 12-18: the "Lossless" and "Hi-Res Lossless" words are one shape with the wave
/// mark, like the Dolby logos, so they stay sharp when the phone enlarges the screen. The shape
/// comes from the same system font at run time (`BadgeWords`), so it must sit where the words sat.
@MainActor
struct BadgeWordsTests {
    static let scale: CGFloat = 10, pad: CGFloat = 4

    /// Today's words, as `AudioBadgeLine` drew them before: a Text by its baseline.
    func textWords(_ text: String) -> some View {
        Color.clear.frame(width: 0, height: 0)
            .overlay(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                Text(text).font(.system(size: AudioBadgeLine.wordsSize, weight: .semibold)).foregroundStyle(PocketPalette.mac.quality)
                    .lineLimit(1).fixedSize()
                    .offset(x: AudioBadgeLine.wordsLeft, y: AudioBadgeLine.wordsBaseline)
            }
    }

    /// Today's wave mark, as `AudioBadgeLine` drew it before.
    var wave: some View {
        Color.clear.frame(width: 0, height: 0)
            .overlay(alignment: .topLeading) {
                MarkShape(WaveMark.fillPath, viewBox: WaveMark.viewBox)
                    .fill(PocketPalette.mac.quality, style: FillStyle(eoFill: true))
                    .frame(width: 14.3, height: 14.3 * WaveMark.viewBox.height / WaveMark.viewBox.width)
                    .fixedSize()
                    .offset(y: AudioBadgeLine.waveTop)
            }
    }

    /// The ink's bounds, in points from the badge's anchor, at 10x; a pixel counts from half cover.
    func ink(_ view: some View) throws -> CGRect {
        let canvas = ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 120, height: 30)
            view.offset(x: Self.pad, y: Self.pad)
        }
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = Self.scale
        let image = try #require(renderer.cgImage)
        // Drawn again into known bytes (RGBA, 8 bits) so the alpha reads are fast.
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        try bytes.withUnsafeMutableBytes { raw in
            let context = try #require(CGContext(
                data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<h {
            for x in 0..<w where bytes[(y * w + x) * 4 + 3] >= 128 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        try #require(maxX >= 0, "no ink")
        return CGRect(x: CGFloat(minX) / Self.scale - Self.pad, y: CGFloat(minY) / Self.scale - Self.pad,
                      width: CGFloat(maxX + 1 - minX) / Self.scale, height: CGFloat(maxY + 1 - minY) / Self.scale)
    }

    /// Within 0.1 pt: one pixel at 10x.
    func expectClose(_ a: CGRect, _ b: CGRect, _ what: String) {
        for (x, y, edge) in [(a.minX, b.minX, "left"), (a.maxX, b.maxX, "right"), (a.minY, b.minY, "top"), (a.maxY, b.maxY, "bottom")] {
            #expect(abs(x - y) <= 0.1 + 1e-6, "\(what) \(edge): \(x) vs \(y)")
        }
    }

    /// The words as `AudioBadgeLine` now draws them: the shape by its baseline.
    func shapeWords(_ text: String) -> some View {
        let words = BadgeWords.shape(text)
        return Color.clear.frame(width: 0, height: 0)
            .overlay(alignment: .topLeading) {
                PlacedShape(source: words.path).fill(PocketPalette.mac.quality)
                    .frame(width: words.width, height: words.ascent + words.descent)
                    .offset(x: AudioBadgeLine.wordsLeft, y: AudioBadgeLine.wordsBaseline - words.ascent)
            }
    }

    @Test func theWordShapeHasTheTextsPlaceAndSize() throws {
        for badge in [AudioBadge.lossless, .hiResLossless] {
            expectClose(try ink(shapeWords(badge.rawValue)), try ink(textWords(badge.rawValue)), "\(badge) words")
            // Made once: the same shape again.
            #expect(BadgeWords.shape(badge.rawValue).path.boundingRect == BadgeWords.shape(badge.rawValue).path.boundingRect)
        }
    }

    /// #1159: Dolby's own Dolby Atmos picture is bundled and read whole.
    @Test func theAtmosPictureLoadsAtItsSize() throws {
        let picture = try #require(AudioBadgeLine.atmosPicture)
        let pixels = try #require(picture.representations.first as? NSBitmapImageRep)
        #expect(pixels.pixelsWide == 665 && pixels.pixelsHigh == 95)
    }

    /// #1159: the picture's ink lands on the traced mark's ink box (12-13 trace: x 0.01-62.98, top
    /// at the logo's top 8.31 under the count's baseline, 8.85 high), within 1 phone pixel at 3x
    /// (0.26 pt at 3.92 px per pt) on each edge. The bottom is 0.15 pt lower (see `atmosWidth`).
    @Test func theAtmosPictureSitsOnTodaysInkBox() throws {
        #expect(abs(AudioBadgeLine.atmosHeight - 9.0) < 0.01)
        let today = CGRect(x: 0.01, y: AudioBadgeLine.dolbyTop, width: 62.97, height: 8.85)
        let now = try ink(AudioBadgeLine(badge: .dolbyAtmos))
        for (a, b, edge) in [(now.minX, today.minX, "left"), (now.maxX, today.maxX, "right"),
                             (now.minY, today.minY, "top"), (now.maxY, today.maxY, "bottom")] {
            #expect(abs(a - b) <= 0.26, "atmos \(edge): \(a) vs \(b)")
        }
    }

    @Test func theBadgeKeepsItsInkWhereItWas() throws {
        for badge in [AudioBadge.lossless, .hiResLossless] {
            let before = try ink(ZStack(alignment: .topLeading) { wave; textWords(badge.rawValue) })
            expectClose(try ink(AudioBadgeLine(badge: badge)), before, "\(badge)")
        }
    }
}

/// Pictures for the design check: Now Playing with Lossless and Hi-Res Lossless (words as a
/// shape) and Dolby Atmos (#1159: Dolby's picture), Pro Max and SE, White and Blue screen, 3x, 2x and 1x:
/// `phone-<phone>-badge-words-<badge>-<glass>-<n>x.png`.
extension PocketSnapshotTests {
    @Test func badgeWordsPicturesForTheDesignCheck() throws {
        for badge in [AudioBadge.lossless, .hiResLossless, .dolbyAtmos] {
            for phone in Self.phones where phone.name != "16" {
                for glass in [ScreenGlass.white, .blue] {
                    var s = badgeNow(badge)
                    s.screenGlass = glass
                    for scale in [3, 2, 1] {
                        let skin = PocketSkin(state: s, interactive: false, phone: true)
                            .environment(\.phoneSafeArea, phone.safe)
                            .environment(\.animationTime, 1)
                            .frame(width: phone.size.width, height: phone.size.height)
                        let renderer = ImageRenderer(content: skin)
                        renderer.scale = CGFloat(scale)
                        let image = try #require(renderer.cgImage)
                        #expect(image.width == Int(phone.size.width) * scale)
                        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
                           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                            let file = "phone-\(phone.name)-badge-words-\(Self.badgeNames[badge]!)-\(glass.rawValue.lowercased())-\(scale)x.png"
                            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(file))
                        }
                    }
                }
            }
        }
    }
}
