import CoreGraphics
import Foundation
import ImageIO

/// CLA-359 (TRY, Jason "Ok" 14:03 JST 12-17): the watch card's cover was soft. The inline
/// thumbnail goes as HEIC when it can: at the same bytes it keeps more detail than JPEG (macOS
/// CI, photo-like cover at 100 px: JPEG 1938 bytes 33.6 dB, HEIC 1196 bytes 34.4 dB, 1643 bytes
/// 35.7 dB). JPEG stays the fallback: ImageIO's HEIC encoder has failed with error -16994 in the
/// simulator, on CI Macs and on iOS 18.4 (Apple forum 785762).
public struct LockThumbnail: Sendable, Equatable {
    /// CLA-359 way B: the log names the path the watch card takes ("heic redrawn" or "jpeg").
    public enum Format: String, Sendable { case jpeg, heic = "heic redrawn" }
    public let data: Data
    public let format: Format
    public let side: Int
    public let quality: Double

    /// The play log line for the chosen thumbnail. No song data.
    public func line(ms: Int) -> String {
        "lock card thumbnail: \(format.rawValue), \(side) px, q\(String(format: "%.2f", quality)), \(data.count) bytes, \(ms) ms"
    }
}

/// CLA-359 (CTO on #966): why a HEIC encode gave no thumbnail, so a cover that is too detailed
/// for the budget does not switch HEIC off for the run (only a failing encoder does).
public enum LockHEICResult: Sendable, Equatable {
    case made(LockThumbnail)
    /// The encoder gave nil (error -16994 and the like): HEIC does not work in this run.
    case encoderFailed
    /// HEIC encoded, but no step fit the budget (a very detailed cover).
    case noFit

    public var thumbnail: LockThumbnail? {
        if case .made(let thumb) = self { thumb } else { nil }
    }
}

extension LockCardContent {
    /// The HEIC steps: at most 100 px (the watch card's 50 points at 2x; an image larger than
    /// needed is a risk on the watch, Apple forum 765871), then smaller sides.
    static let heicSides = [100, 84, 72]
    /// Tried from the best down. HEIC sizes do not fall in step with quality, so each step is
    /// measured, and the first that fits (`coverFits`) wins.
    static let heicQualities = [0.85, 0.75, 0.65, 0.55, 0.45, 0.35, 0.25]

    /// The HEIC thumbnail of `image` that fits the budget, or nil when HEIC does not encode here
    /// or no step fits (the caller keeps the JPEG). `encode`: for tests.
    public static func heicThumbnail(of image: CGImage, maxBytes: Int = maxCoverBytes,
                                     encode: ((CGImage, Double) -> Data?)? = nil) -> LockThumbnail? {
        heicResult(of: image, maxBytes: maxBytes, encode: encode).thumbnail
    }

    /// The HEIC thumbnail with the reason when there is none.
    public static func heicResult(of image: CGImage, maxBytes: Int = maxCoverBytes,
                                  encode: ((CGImage, Double) -> Data?)? = nil) -> LockHEICResult {
        let encode = encode ?? { heicForTheWatch($0, quality: $1) }  // CLA-359 way B: nil -> .encoderFailed, JPEG stays
        for side in heicSides {
            guard let small = scaled(image, side: side) else { return .noFit }
            for quality in heicQualities {
                // Nil from the encoder: HEIC does not work here (error -16994); the JPEG stays.
                guard let data = encode(small, quality) else { return .encoderFailed }
                if coverFits(data, maxBytes: maxBytes) { return .made(LockThumbnail(data: data, format: .heic, side: side, quality: quality)) }
            }
        }
        return .noFit
    }

    static func heic(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.heic" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

// MARK: CLA-359 way B: the watch card redraws a HEIC cover

extension LockCardContent {
    /// The inline cover as every card draws it: the watch and CarPlay `.small` card, and the
    /// lock card and expanded island when the sharp file is missing (`card(sharp:)`). CLA-362
    /// (build 117): with the raw HEIC decode the whole watch card showed the system placeholder.
    /// A JPEG cover is today's image, untouched (proven on his watch, builds 116 and 119). A HEIC
    /// cover is redrawn (`plainBitmap`) before `Image` gets it. nil: the notes picture.
    public var plainCoverImage: CGImage? {
        guard coverIsHEIC else { return coverImage }
        guard let cover, let source = CGImageSourceCreateWithData(cover as CFData, nil) else { return nil }
        return Self.plainBitmap(source)
    }

    /// The image decoded at once and drawn into an owned sRGB bitmap, 8 bits per component, no
    /// alpha, at its own pixel size. nil when it does not decode or draw.
    static func plainBitmap(_ source: CGImageSource) -> CGImage? {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, options),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
    }

    /// The HEIC encoder, counted as working only when the watch card can redraw its bytes.
    static func heicForTheWatch(_ image: CGImage, quality: Double) -> Data? {
        guard let data = heic(image, quality: quality),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              plainBitmap(source) != nil else { return nil }
        return data
    }

    /// The lock card's and the expanded island's cover: the sharp file, or else the inline
    /// cover as `plainCoverImage` gives it (CTO on #978: a raw HEIC decode never reaches a card).
    func card(sharp: CGImage?) -> CGImage? { sharp ?? plainCoverImage }

    /// Whether the cover bytes are HEIC.
    var coverIsHEIC: Bool {
        guard let cover, let source = CGImageSourceCreateWithData(cover as CFData, nil),
              let type = CGImageSourceGetType(source) else { return false }
        return (type as String) == "public.heic"
    }
}
