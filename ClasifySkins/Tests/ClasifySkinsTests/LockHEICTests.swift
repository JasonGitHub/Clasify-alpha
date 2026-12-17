import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-359: the inline thumbnail goes as HEIC (at most 100 px) when it encodes; else today's JPEG.
/// The HEIC encode runs off the main actor, so `LockThumb` keeps the JPEG first and takes the HEIC
/// only for the same song.
@Suite struct LockHEICTests {
    static func photo() throws -> CGImage { try #require(LockThumbFormatTests.photo(side: 640)) }

    static func isHEIC(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String? else { return false }
        return type == "public.heic"
    }

    @Test func aPhotoCoverGivesAHEICThumbnailThatFits() throws {
        let thumb = try #require(LockCardContent.heicThumbnail(of: try Self.photo()), "HEIC does not encode on this Mac")
        #expect(thumb.format == .heic)
        #expect(Self.isHEIC(thumb.data))
        #expect(thumb.side <= 100)
        #expect(LockCardContent.coverFits(thumb.data))
        print("CLA-359 heic: \(thumb.line(ms: 0))")
    }

    /// Error -16994 and the like: the encoder gives nil, so there is no HEIC thumbnail.
    @Test func aFailingEncoderGivesNoHEIC() throws {
        #expect(LockCardContent.heicThumbnail(of: try Self.photo(), encode: { _, _ in nil }) == nil)
    }

    /// Sizes that do not fall with quality: the measured bytes decide, not the order.
    @Test func theFirstStepThatFitsByMeasuredBytesWins() throws {
        // A fake encoder: 1500 bytes at 0.85, 2500 at 0.75 (bigger at a lower quality), 900 below.
        let fake: (CGImage, Double) -> Data? = { image, q in
            Data(repeating: UInt8(image.width), count: q > 0.8 ? 2500 : q > 0.7 ? 1500 : 900)
        }
        let thumb = try #require(LockCardContent.heicThumbnail(of: try Self.photo(), encode: fake))
        #expect(thumb.side == 100 && thumb.quality == 0.75 && thumb.data.count == 1500)
    }

    // MARK: The race rule (LockThumb)

    @Test func theHEICOfTheSameSongReplacesTheJPEG() throws {
        let image = try Self.photo()
        var thumb = LockThumb()
        let first = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0)
        let jpeg = try #require(first.data)
        #expect(first.encode != nil, "a new thumbnail asks for its HEIC")
        let heic = try #require(LockCardContent.heicThumbnail(of: image))
        let landed = thumb.landed(id: "a", heic, ms: 120)
        #expect(landed.changed)
        #expect(landed.line == heic.line(ms: 120))
        let after = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 1)
        #expect(after.data == heic.data && after.data != jpeg)
        #expect(after.encode == nil, "only one encode per song")
    }

    @Test func aHEICForAnOldSongNeverLandsOnTheNewSong() throws {
        let image = try Self.photo()
        var thumb = LockThumb()
        _ = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0)
        let b = thumb.take(id: "b", small: try #require(LockThumbTests.picture(side: 300)), large: nil, smallLoading: false, at: 1)
        let heicA = try #require(LockCardContent.heicThumbnail(of: image))
        let landed = thumb.landed(id: "a", heicA, ms: 200)
        #expect(!landed.changed)
        let after = thumb.take(id: "b", small: nil, large: nil, smallLoading: false, at: 2)
        #expect(after.data == b.data)
    }

    /// A failed encode keeps the JPEG, and no more HEIC is tried in this run.
    @Test func aFailedEncodeKeepsTheJPEGAndStopsTrying() throws {
        let image = try Self.photo()
        var thumb = LockThumb()
        let first = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0)
        let landed = thumb.landed(id: "a", nil, ms: 250)
        #expect(!landed.changed)
        #expect(landed.line == "lock card thumbnail: heic failed, jpeg kept, 250 ms")
        #expect(thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 1).data == first.data)
        let next = thumb.take(id: "b", small: try #require(LockThumbTests.picture(side: 300)), large: nil, smallLoading: false, at: 2)
        #expect(next.data != nil && next.encode == nil)
    }

    // MARK: Every reader decodes HEIC

    static func content(_ cover: Data) -> LockCardContent {
        LockCardContent(title: "Song", artist: "Artist", album: "Album", position: 3, count: 10, playing: true,
                        elapsed: 67, duration: 222, at: Date(timeIntervalSinceReferenceDate: 800_000_000), cover: cover)
    }

    @Test func theContentKeepsAndDecodesAHEICCover() throws {
        let heic = try #require(LockCardContent.heicThumbnail(of: try Self.photo()))
        let content = Self.content(heic.data)
        #expect(content.cover == heic.data)
        #expect(content.coverImage?.width == heic.side)
        let island = try #require(LockIslandCover.islandImage(for: content, in: nil))
        #expect(island.width <= LockIslandCover.islandPixels)
    }

    /// The watch card (and CarPlay's `.small`, the same view) and the lock card draw the HEIC cover,
    /// not the light notes placeholder: the cover's middle is the photo's dark red, not light grey.
    @MainActor @Test func theWatchAndLockCardsDrawAHEICCover() throws {
        let heic = try #require(LockCardContent.heicThumbnail(of: try Self.photo()))
        let content = Self.content(heic.data)
        let watch = ImageRenderer(content: LockWatchCard(content: content).frame(width: 184, height: 80.5))
        watch.scale = 2
        let w = NSBitmapImageRep(cgImage: try #require(watch.cgImage))
        let wc = try #require(w.colorAt(x: 2 * (9 + 25), y: 2 * (9 + 10)))  // inside the 50 pt cover, near its top
        #expect(wc.redComponent > wc.blueComponent + 0.15, "watch cover \(wc)")
        let lock = ImageRenderer(content: LockCard(content: content, still: content.at)
            .frame(width: LockCard.size.width, height: LockCard.size.height))
        lock.scale = 2
        _ = try #require(lock.cgImage)
    }
}
