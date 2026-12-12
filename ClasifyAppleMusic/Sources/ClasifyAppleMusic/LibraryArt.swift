import CoreGraphics

/// A library song's cover, from the platform's own library framework: iTunesLibrary on the Mac
/// (`AppleMusicArt`), MediaPlayer on the iPhone (`PhoneMusicArt`). Shared, so both shells give
/// `ArtworkLoader` the same image. Memory only.
public enum LibraryArt {
    /// An image from the library. CGImage is immutable, so it is safe to hand to another actor;
    /// the wrapper only says so to the compiler.
    public struct Image: @unchecked Sendable {
        public let cgImage: CGImage
        public init(cgImage: CGImage) { self.cgImage = cgImage }
    }

    /// `source` scaled to fill a square of `side` pixels, centered, in sRGB. nil when no context.
    public static func square(_ source: CGImage, side: Int) -> Image? {
        guard side > 0, source.width > 0, source.height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let scale = Double(side) / Double(min(source.width, source.height))
        let width = Double(source.width) * scale, height = Double(source.height) * scale
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: (Double(side) - width) / 2, y: (Double(side) - height) / 2, width: width, height: height))
        return context.makeImage().map { Image(cgImage: $0) }
    }
}
