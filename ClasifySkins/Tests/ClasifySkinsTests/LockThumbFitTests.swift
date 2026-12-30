import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-354 (build 114 log, 23:28:06 JST 12-16): "lock card thumbnail: none, did not fit" for a
/// detailed classical album cover, and "still none after 10 s, did not fit". `thumbnail(of:)` gave
/// nil, so the watch and CarPlay showed the notes placeholder. A thumbnail must ALWAYS fit.
@Suite struct LockThumbFitTests {
    /// The worst case for JPEG: every pixel a random colour (fixed seed, so each run is the same).
    static func noise(side: Int) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let bytes = context.data?.assumingMemoryBound(to: UInt8.self)
        else { return nil }
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        for i in 0..<(side * side * 4) {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            bytes[i] = UInt8(truncatingIfNeeded: seed >> 56)
        }
        return context.makeImage()
    }

    /// macOS CI (run 49820679757): the noisy cover fits 2000 bytes at 72 px, quality 0.35 (1114
    /// bytes), but the iPhone gave "did not fit" for a real cover. Whatever its encoder makes, the
    /// steps must go on down: at a 1000-byte budget the noisy cover must still give a thumbnail
    /// (the JPEG header alone is about 770 bytes).


    /// Prints the JPEG size of the noisy cover at each side and quality, and of a one-colour 8 px
    /// picture (the fixed header cost), so the steps can be chosen from real numbers.

    /// A cover that fit before gives the same bytes: the first nine steps are the built ones.

    /// The last step fits the tightest budget the steps promise, for the worst picture.

    /// The "did not fit" line carries numbers, and no IDs or names.

    // MARK: Pictures for the CTO: the normal thumbnail next to the lowest step, real size

    static let at = Date(timeIntervalSinceReferenceDate: 800_000_000)

    static func content(cover: Data) -> LockCardContent {
        LockCardContent(title: "Goldberg Variations, BWV 988: Aria", artist: "Glenn Gould", album: "Bach: The Goldberg Variations",
                        position: 3, count: 10, playing: true, elapsed: 67, duration: 222, at: at, cover: cover)
    }

    @MainActor func save(_ view: some View, width: CGFloat, height: CGFloat, name: String) throws {
        for scale in [2, 1] {
            let renderer = ImageRenderer(content: view.frame(width: width, height: height))
            renderer.scale = CGFloat(scale)
            let image = try #require(renderer.cgImage)
            #expect(image.width == Int(width) * scale, "\(name)")
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
               let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("cla354-\(name)\(scale == 1 ? "-1x" : "").png"))
            }
        }
    }

    /// The watch card (45 mm) and the phone card with no sharp file (it draws the thumbnail):
    /// the built thumbnail, the lowest step, and the noisy cover at the step it gets.
}
