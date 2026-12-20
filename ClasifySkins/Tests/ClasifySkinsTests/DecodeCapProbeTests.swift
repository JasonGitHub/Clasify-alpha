import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Plan 3 rule 2 (CLA-379), probe only: how long a large Apple Music cover takes to decode in
/// full (as `ArtworkLoader.decodeOffMain` does today) and capped at 660 px
/// (`CGImageSourceCreateThumbnailAtIndex`, the planned decode cap). A photo-like JPEG at 1200
/// and 1320 px, q0.8, is decoded 20 times each way; the medians go to the test log as
/// "DECODE PROBE" lines. The CTO's stop rule: capped slower than full by more than 5 ms.
@Suite struct DecodeCapProbeTests {
    static let cap = 660
    static let runs = 20

    /// A photo-like square picture: soft color fields, edges and fine noise, so the JPEG has
    /// the detail of a real cover (a flat picture would decode unrealistically fast).
    static func photo(side: Int) -> CGImage? {
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let row = context.bytesPerRow
        var seed: UInt32 = 0x9E37_79B9
        for y in 0..<side {
            for x in 0..<side {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let noise = Int(seed >> 27) - 16
                let fx = Double(x) / Double(side), fy = Double(y) / Double(side)
                let wave = sin(fx * 23 + fy * 7) * cos(fy * 17 - fx * 5)
                let r = 128 + 90 * sin(fx * 3.1) + 30 * wave
                let g = 110 + 80 * cos(fy * 2.3 + fx) + 30 * wave
                let b = 100 + 70 * sin((fx + fy) * 4.7) - 25 * wave
                let i = y * row + x * 4
                pixels[i] = 255
                pixels[i + 1] = UInt8(max(0, min(255, Int(r) + noise)))
                pixels[i + 2] = UInt8(max(0, min(255, Int(g) + noise)))
                pixels[i + 3] = UInt8(max(0, min(255, Int(b) + noise)))
            }
        }
        return context.makeImage()
    }

    static func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// Today: `ArtworkLoader.decodeOffMain`.
    static func full(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    /// The planned cap: never larger than `cap` on the long side, never upscaled.
    static func capped(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: cap,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func median(_ decode: (Data) -> CGImage?, _ data: Data) -> (ms: Double, side: Int) {
        var times: [Double] = [], side = 0
        _ = decode(data)  // warm up
        for _ in 0..<runs {
            let start = DispatchTime.now().uptimeNanoseconds
            let image = decode(data)
            times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            side = image?.width ?? 0
        }
        times.sort()
        return ((times[runs / 2 - 1] + times[runs / 2]) / 2, side)
    }

    @Test(arguments: [1200, 1320])
    func cappedAgainstFull(side: Int) throws {
        let data = try #require(Self.photo(side: side).flatMap(Self.jpeg))
        let full = Self.median(Self.full, data), capped = Self.median(Self.capped, data)
        print(String(format: "DECODE PROBE %ld px JPEG q0.8 (%ld KB): full %.2f ms (%ld px), capped %.2f ms (%ld px), capped - full %+.2f ms",
                     side, data.count / 1024, full.ms, full.side, capped.ms, capped.side, capped.ms - full.ms))
        #expect(full.side == side)
        #expect(capped.side == Self.cap)
    }
}
