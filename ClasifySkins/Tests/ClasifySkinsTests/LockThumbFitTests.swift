import CoreGraphics
import Foundation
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
    @Test func aNoisyCoverFitsEvenATightBudget() throws {
        let large = try #require(Self.noise(side: 640))
        let data = try #require(LockCardContent.thumbnail(of: large, maxBytes: 1000), "no thumbnail under 1000 bytes")
        #expect(LockCardContent.coverFits(data, maxBytes: 1000))
    }

    @Test func aNoisyCoverGivesAThumbnailThatFits() throws {
        let large = try #require(Self.noise(side: 640))
        let data = try #require(LockCardContent.thumbnail(of: large), "a noisy cover gives no thumbnail")
        #expect(LockCardContent.coverFits(data))
        #expect(LockCardContent.thumbnail(small: nil, large: large) != nil)
    }

    /// Prints the JPEG size of the noisy cover at each side and quality, and of a one-colour 8 px
    /// picture (the fixed header cost), so the steps can be chosen from real numbers.
    @Test func printTheSizes() throws {
        let large = try #require(Self.noise(side: 640))
        for side in [120, 96, 72, 56, 40, 28, 20, 12, 8] {
            let small = try #require(LockCardContent.scaled(large, side: side))
            let sizes = [0.7, 0.5, 0.35, 0.2, 0.1, 0.0].map { q in LockCardContent.jpeg(small, quality: q)?.count ?? -1 }
            print("CLA-354 size: noise side \(side): \(sizes) bytes at quality 0.7, 0.5, 0.35, 0.2, 0.1, 0.0")
        }
        let flat = try #require(LockThumbTests.picture(side: 8))
        print("CLA-354 size: detailed 8 px at 0.7: \(LockCardContent.jpeg(flat, quality: 0.7)?.count ?? -1) bytes")
        let detailed = try #require(LockThumbTests.picture(side: 640))
        print("CLA-354 size: detailed 640 -> thumbnail \(LockCardContent.thumbnail(of: detailed)?.count ?? -1) bytes")
    }
}
