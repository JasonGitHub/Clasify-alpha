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

    /// #1423: at the standard text size every size is drawn as `Font.custom(_:size:)` drew it.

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

    /// k = 1 (the Mac, and anything outside the phone screen): the very same picture.
}
