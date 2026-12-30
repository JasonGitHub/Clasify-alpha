import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import ClasifySkins

/// CLA-354 (build 112 log, 22:27:22 JST 12-16): an outside album song went to the lock card with no
/// thumbnail (335 bytes) while its large cover was in memory, and no thumbnail came in the next 50 s,
/// so the watch and CarPlay showed the notes placeholder. The thumbnail now comes from the large
/// cover when the small one is not in memory, and the first one is kept for the song.
@Suite struct LockThumbTests {
    /// A detailed picture (stripes, rings and a gradient) drawn at `side` pixels from one 1200 px
    /// source, as the 300 px and 640 px covers of one album are.
    static func picture(side: Int) -> CGImage? {
        let big = 1200
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: big, height: big, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(srgbRed: 0.15, green: 0.3, blue: 0.6, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: big, height: big))
        for i in stride(from: 0, to: big, by: 40) {
            context.setFillColor(CGColor(srgbRed: 0.95, green: 0.75, blue: 0.3, alpha: 0.6))
            context.fill(CGRect(x: i, y: 0, width: 14, height: big))
            context.setStrokeColor(CGColor(srgbRed: 0.9, green: 0.2, blue: 0.3, alpha: 0.7))
            context.setLineWidth(6)
            context.strokeEllipse(in: CGRect(x: big / 2 - i / 2, y: big / 2 - i / 2, width: i, height: i))
        }
        guard let source = context.makeImage() else { return nil }
        return LockCardContent.scaled(source, side: side)
    }

    /// The RGB bytes of a JPEG, decoded and drawn at `side` pixels.
    static func pixels(_ data: Data, side: Int) -> [UInt8]? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let bytes = context.data else { return nil }
        return Array(UnsafeBufferPointer(start: bytes.assumingMemoryBound(to: UInt8.self), count: side * side * 4))
    }


    /// The same picture: from 640 px and from 300 px the thumbnail differs by a few levels at most.


    /// The first thumbnail of a song stays: the small cover that comes later does not make other
    /// bytes, so `differs(cover)` sends no second card for the same picture.

    /// One line when a song's card goes with no thumbnail, with the reason; one more if it is still
    /// missing 10 s later (to see a load that hangs); never a line on every 250 ms tick.
}
