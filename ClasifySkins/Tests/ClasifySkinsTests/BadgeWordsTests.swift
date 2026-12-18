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
                Text(text).font(.system(size: AudioBadgeLine.wordsSize, weight: .semibold)).foregroundStyle(AudioBadgeLine.ink)
                    .lineLimit(1).fixedSize()
                    .offset(x: AudioBadgeLine.wordsLeft, y: AudioBadgeLine.wordsBaseline)
            }
    }

    /// Today's wave mark, as `AudioBadgeLine` drew it before.
    var wave: some View {
        Color.clear.frame(width: 0, height: 0)
            .overlay(alignment: .topLeading) {
                MarkShape(WaveMark.fillPath, viewBox: WaveMark.viewBox)
                    .fill(AudioBadgeLine.ink, style: FillStyle(eoFill: true))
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
        let bits = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<bits.pixelsHigh {
            for x in 0..<bits.pixelsWide where (bits.colorAt(x: x, y: y)?.alphaComponent ?? 0) >= 0.5 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        try #require(maxX >= 0, "no ink")
        return CGRect(x: CGFloat(minX) / Self.scale - Self.pad, y: CGFloat(minY) / Self.scale - Self.pad,
                      width: CGFloat(maxX + 1 - minX) / Self.scale, height: CGFloat(maxY + 1 - minY) / Self.scale)
    }

    func expectClose(_ a: CGRect, _ b: CGRect, _ what: String) {
        for (x, y, edge) in [(a.minX, b.minX, "left"), (a.maxX, b.maxX, "right"), (a.minY, b.minY, "top"), (a.maxY, b.maxY, "bottom")] {
            #expect(abs(x - y) <= 0.1, "\(what) \(edge): \(x) vs \(y)")
        }
    }

    @Test func theWordShapeHasTheTextsPlaceAndSize() throws {
        for badge in [AudioBadge.lossless, .hiResLossless] {
            let words = BadgeWords.shape(badge.rawValue)
            let shape = words.path.boundingRect
                .offsetBy(dx: AudioBadgeLine.wordsLeft, dy: AudioBadgeLine.wordsBaseline - words.ascent)
            expectClose(shape, try ink(textWords(badge.rawValue)), "\(badge) words")
            // Made once: the same shape again.
            #expect(BadgeWords.shape(badge.rawValue).path.boundingRect == words.path.boundingRect)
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
/// shape) and Dolby Atmos (unchanged), Pro Max and SE, White and Blue screen, 3x, 2x and 1x:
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
