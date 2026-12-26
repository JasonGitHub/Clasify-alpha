import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Jason 13:44 JST 12-18: phone text is made at the final pixels (`SharpText`). The text must keep
/// its place and size on the phone, and the Mac must draw exactly what it drew.
@MainActor
struct SharpTextTests {
    static let k: CGFloat = 440 * PhoneLook.screenShare / Pocket.screenWidth  // the Pro Max

    /// #1423: `Font.custom(_:size:)` follows the iPhone's text size setting, so the title and MENU
    /// were drawn too large. The device's text has a fixed size. (macOS draws no text sizes: the
    /// Simulator walk's "text size" steps check the picture.)
    @Test func theDeviceFontIgnoresTheTextSizeSetting() {
        let name = "Helvetica Neue"
        #expect(Font.custom(name, size: 13) != Font.custom(name, fixedSize: 13))  // the check can tell them apart
        #expect(Font.helvetica(13, bold: true) == Font.custom(name, fixedSize: 13).weight(.bold))
        #expect(Font.helvetica(11, weight: .medium) == Font.custom(name, fixedSize: 11).weight(.medium))
    }

    /// #1423: at the standard text size every size is drawn as `Font.custom(_:size:)` drew it.
    @Test func theFixedFontKeepsTheStandardPicture() throws {
        func png(_ font: Font) throws -> Data {
            let renderer = ImageRenderer(content: Text("Playlists 0123").font(font).padding(4))
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            return try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        }
        for tenths in stride(from: 70, through: 500, by: 3) {
            let size = CGFloat(tenths) / 10
            #expect(try png(.helvetica(size, bold: true)) == png(.custom("Helvetica Neue", size: size).weight(.bold)), "size \(size)")
        }
    }

    /// Ink bounds, in final points, of `view` laid out at the unit size and enlarged by `k`, as
    /// `PhoneBody` does, drawn at 4x; a pixel counts from half cover.
    func ink(_ view: some View, k: CGFloat = Self.k) throws -> CGRect {
        let canvas = ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 240, height: 90)
            view
                .transformEnvironment(\.pocketMeasures) { $0.pointsPerUnit = k }
                .frame(width: 240, height: 90, alignment: .topLeading)
                .scaleEffect(k, anchor: .topLeading)
        }
        .frame(width: 240 * k, height: 90 * k, alignment: .topLeading)
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = 4
        let image = try #require(renderer.cgImage)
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
        return CGRect(x: CGFloat(minX) / 4, y: CGFloat(minY) / 4, width: CGFloat(maxX + 1 - minX) / 4, height: CGFloat(maxY + 1 - minY) / 4)
    }

    /// The sharp ink `a` against today's enlarged ink `b`, edge by edge. `sharp` gives the edges
    /// where the sharp text differs on purpose, with the new value (final points).
    func expectSame(_ a: CGRect, _ b: CGRect, _ what: String, sharp: [String: CGFloat] = [:]) {
        for (x, y, edge) in [(a.minX, b.minX, "left"), (a.maxX, b.maxX, "right"), (a.minY, b.minY, "top"), (a.maxY, b.maxY, "bottom")] {
            let want = sharp[edge] ?? y
            #expect(abs(x - want) <= 0.5, "\(what) \(edge): \(x) vs \(want) (enlarged \(y))")
        }
    }

    /// Each kind of phone text: a title, the count, a padded row label, a truncated line, a
    /// wrapped message with line spacing, kerned words, and text by its baseline next to other text.
    ///
    /// Jason picked "A: Sharp text" (00:48 JST 12-19, Designer 3's A/B card): sharp text set at
    /// the final size, which SwiftUI sets up to 4.5 % narrower at the small sizes and up to about
    /// 1 pt higher or lower than today's enlarged text. With the CTO's word, the new values below
    /// (`sharp:`) are the ones the first CI run of #1022 measured; every other edge keeps today's place.
    @Test func phoneTextKeepsItsPlaceAndSize() throws {
        let ink = Color(hex: 0x292929)
        expectSame(try self.ink(Text("Now Playing").pocketFont(13, bold: true).padding(.leading, 8.5)),
                   try self.ink(Text("Now Playing").font(.helvetica(13, bold: true)).padding(.leading, 8.5)), "title")
        expectSame(try self.ink(Text("615 of 773").pocketFont(11.7, bold: true).lineLimit(1).fixedSize().padding(10)),
                   try self.ink(Text("615 of 773").font(.helvetica(11.7, bold: true)).lineLimit(1).fixedSize().padding(10)), "count",
                   sharp: ["right": 85.0])
        let long = "The Longest Song Title That Never Seems to End at All"
        expectSame(try self.ink(Text(long).pocketFont(13, bold: true).lineLimit(1).frame(width: 120, alignment: .leading)),
                   try self.ink(Text(long).font(.helvetica(13, bold: true)).lineLimit(1).frame(width: 120, alignment: .leading)), "truncated")
        let message = "Sign in to Apple Music on this iPhone, then come back to myPod."
        expectSame(try self.ink(SharpText { b in Text(message).font(.helvetica(11 * b)).lineSpacing(2 * b) }
                                    .multilineTextAlignment(.center).frame(width: 180)),
                   try self.ink(Text(message).font(.helvetica(11)).lineSpacing(2).multilineTextAlignment(.center).frame(width: 180)),
                   "message", sharp: ["left": 8.0, "right": 226.5])
        expectSame(try self.ink(SharpText { b in Text("Keep listening.").font(.helvetica(17 * b, bold: true)).kerning(-0.2 * b) }),
                   try self.ink(Text("Keep listening.").font(.helvetica(17, bold: true)).kerning(-0.2)), "kerned",
                   sharp: ["right": 150.5, "top": 5.25, "bottom": 25.25])
        expectSame(try self.ink(HStack(alignment: .firstTextBaseline, spacing: 4) {
                       Text("1:40").font(.helvetica(20, bold: true)).foregroundStyle(ink).hidden()
                       Text("Lossless").pocketFont(9.52, weight: .semibold)
                   }),
                   try self.ink(HStack(alignment: .firstTextBaseline, spacing: 4) {
                       Text("1:40").font(.helvetica(20, bold: true)).foregroundStyle(ink).hidden()
                       Text("Lossless").font(.helvetica(9.52, weight: .semibold))
                   }), "baseline", sharp: ["right": 104.25, "top": 17.5])
    }

    /// k = 1 (the Mac, and anything outside the phone screen): the very same picture.
    @Test func onTheMacTheTextIsDrawnAsBefore() throws {
        func png(_ view: some View) throws -> Data {
            let renderer = ImageRenderer(content: view.frame(width: 200, height: 40, alignment: .topLeading))
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            return try #require(data)
        }
        #expect(try png(Text("Now Playing").pocketFont(13, bold: true)) == png(Text("Now Playing").font(.helvetica(13, bold: true))))
        #expect(try png(Text("Settings").pocketFont(11, weight: .medium)) == png(Text("Settings").font(.helvetica(11, weight: .medium))))
        #expect(try png(SharpText { b in Text("Keep listening.").font(.helvetica(17 * b, bold: true)).kerning(-0.2 * b) })
                == png(Text("Keep listening.").font(.helvetica(17, bold: true)).kerning(-0.2)))
    }
}
