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
    static func photo() throws -> CGImage { try #require(photo(side: 640)) }

    /// A photo-like cover: a red-to-dark sky, a dark figure, a face (eyes, mouth), hair-like
    /// strokes, a white band with printed title letters and a little grain (no real cover is used).
    static func photo(side: Int) -> CGImage? {
        let big = 1200
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: big, height: big, bitsPerComponent: 8, bytesPerRow: big * 4, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient = CGGradient(colorsSpace: space, colors: [CGColor(srgbRed: 0.85, green: 0.2, blue: 0.25, alpha: 1),
                                                                    CGColor(srgbRed: 0.1, green: 0.05, blue: 0.1, alpha: 1)] as CFArray,
                                        locations: [0, 1])
        else { return nil }
        c.drawLinearGradient(gradient, start: CGPoint(x: 0, y: big), end: CGPoint(x: big, y: 0), options: [])
        c.setFillColor(CGColor(srgbRed: 0.05, green: 0.05, blue: 0.06, alpha: 1))
        c.fillEllipse(in: CGRect(x: 250, y: -200, width: 700, height: 900))
        c.setFillColor(CGColor(srgbRed: 0.93, green: 0.78, blue: 0.68, alpha: 1))
        c.fillEllipse(in: CGRect(x: 430, y: 520, width: 330, height: 420))
        c.setStrokeColor(CGColor(srgbRed: 0.02, green: 0.02, blue: 0.02, alpha: 0.85))
        for i in 0..<60 {
            c.setLineWidth(CGFloat(3 + i % 5))
            c.move(to: CGPoint(x: 380 + i * 8, y: 1000))
            c.addCurve(to: CGPoint(x: 330 + i * 9, y: 450), control1: CGPoint(x: 300 + i * 5, y: 900),
                       control2: CGPoint(x: 460 + i * 6, y: 650))
            c.strokePath()
        }
        c.setFillColor(CGColor(srgbRed: 0.12, green: 0.08, blue: 0.08, alpha: 1))
        c.fillEllipse(in: CGRect(x: 520, y: 780, width: 40, height: 22))
        c.fillEllipse(in: CGRect(x: 630, y: 780, width: 40, height: 22))
        c.setFillColor(CGColor(srgbRed: 0.6, green: 0.15, blue: 0.2, alpha: 1))
        c.fillEllipse(in: CGRect(x: 550, y: 620, width: 90, height: 30))
        c.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.9))
        c.fill(CGRect(x: 80, y: 1050, width: 520, height: 70))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        ("LIVE AT THE HALL" as NSString).draw(at: NSPoint(x: 95, y: 1058),
                                              withAttributes: [.font: NSFont.boldSystemFont(ofSize: 50), .foregroundColor: NSColor.black])
        NSGraphicsContext.restoreGraphicsState()
        if let bytes = c.data?.assumingMemoryBound(to: UInt8.self) {
            var seed: UInt64 = 7
            for i in stride(from: 0, to: big * big * 4, by: 4) {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1
                let n = Int(seed >> 59) - 16
                for k in 0..<3 { bytes[i + k] = UInt8(clamping: Int(bytes[i + k]) + n / 2) }
            }
        }
        guard let source = c.makeImage() else { return nil }
        return LockCardContent.scaled(source, side: side)
    }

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
        var thumb = LockThumb(heic: true)
        let first = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0)
        let jpeg = try #require(first.data)
        #expect(first.encode != nil, "a new thumbnail asks for its HEIC")
        let heic = try #require(LockCardContent.heicThumbnail(of: image))
        let landed = thumb.landed(id: "a", .made(heic), ms: 120)
        #expect(landed.changed)
        #expect(landed.line == heic.line(ms: 120))
        let after = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 1)
        #expect(after.data == heic.data && after.data != jpeg)
        #expect(after.encode == nil, "only one encode per song")
    }

    @Test func aHEICForAnOldSongNeverLandsOnTheNewSong() throws {
        let image = try Self.photo()
        var thumb = LockThumb(heic: true)
        _ = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0)
        let b = thumb.take(id: "b", small: LockThumbTests.picture(side: 300), large: nil, smallLoading: false, at: 1)
        let heicA = try #require(LockCardContent.heicThumbnail(of: image))
        let landed = thumb.landed(id: "a", .made(heicA), ms: 200)
        #expect(!landed.changed)
        let after = thumb.take(id: "b", small: nil, large: nil, smallLoading: false, at: 2)
        #expect(after.data == b.data)
    }

    /// A failed encode keeps the JPEG, and no more HEIC is tried in this run.
    @Test func aFailedEncodeKeepsTheJPEGAndStopsTrying() throws {
        let image = try Self.photo()
        var thumb = LockThumb(heic: true)
        let first = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0)
        let landed = thumb.landed(id: "a", .encoderFailed, ms: 250)
        #expect(!landed.changed)
        #expect(landed.line == "lock card thumbnail: heic failed, jpeg kept, 250 ms")
        #expect(thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 1).data == first.data)
        let next = thumb.take(id: "b", small: LockThumbTests.picture(side: 300), large: nil, smallLoading: false, at: 2)
        #expect(next.data != nil && next.encode == nil)
    }

    /// CTO on #966: a cover too detailed for the budget is not an encoder fault. HEIC stays on.
    @Test func aCoverThatDoesNotFitKeepsHEICOnForTheNextSong() throws {
        let image = try Self.photo()
        #expect(LockCardContent.heicResult(of: image, maxBytes: 100) == .noFit)
        #expect(LockCardContent.heicResult(of: image, encode: { _, _ in nil }) == .encoderFailed)
        var thumb = LockThumb(heic: true)
        let first = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0)
        let landed = thumb.landed(id: "a", .noFit, ms: 300)
        #expect(!landed.changed)
        #expect(landed.line == "lock card thumbnail: heic did not fit, jpeg kept, 300 ms")
        #expect(thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 1).data == first.data)
        let next = thumb.take(id: "b", small: LockThumbTests.picture(side: 300), large: nil, smallLoading: false, at: 2)
        #expect(next.encode != nil, "the next song still asks for HEIC")
    }

    /// CTO on #966 (the CLA-354 case): no JPEG step fits, so HEIC is tried; the card has no cover
    /// until it lands, as today, and then gets it. Asked once per song, not on every tick.
    @Test func whenNoJPEGFitsHEICIsTried() throws {
        let image = try Self.photo()
        var thumb = LockThumb(jpeg: { _ in nil }, heic: true)
        let first = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0)
        #expect(first.data == nil)
        #expect(first.encode != nil)
        #expect(thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0.25).encode == nil)
        let heic = try #require(LockCardContent.heicThumbnail(of: image))
        #expect(thumb.landed(id: "a", .made(heic), ms: 240).changed)
        #expect(thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0.5).data == heic.data)
        // An earlier song's HEIC does not land on a song with no JPEG either.
        _ = thumb.take(id: "b", small: image, large: nil, smallLoading: false, at: 1)
        _ = thumb.take(id: "c", small: image, large: nil, smallLoading: false, at: 2)
        #expect(!thumb.landed(id: "b", .made(heic), ms: 240).changed)
        #expect(thumb.take(id: "c", small: image, large: nil, smallLoading: false, at: 3).data == nil)
    }

    /// A song with no JPEG whose HEIC did not fit either is not encoded again on every tick.
    @Test func aSongWithNoFitIsAskedOnlyOnce() throws {
        let image = try Self.photo()
        var thumb = LockThumb(jpeg: { _ in nil }, heic: true)
        #expect(thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0).encode != nil)
        let landed = thumb.landed(id: "a", .noFit, ms: 250)
        #expect(!landed.changed)
        #expect(landed.line == "lock card thumbnail: heic did not fit, no cover, 250 ms", "no JPEG was kept")
        #expect(thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0.25).encode == nil)
        #expect(thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0.5).encode == nil)
        #expect(!thumb.landed(id: "a", .noFit, ms: 250).changed, "a second landing for the same ask is dropped")
        #expect(thumb.take(id: "b", small: image, large: nil, smallLoading: false, at: 1).encode != nil)
        #expect(thumb.landed(id: "b", .encoderFailed, ms: 260).line == "lock card thumbnail: heic failed, no cover, 260 ms")
    }

    // MARK: CLA-362: the switch

    /// CLA-368 (build 121: the watch cover all black with way B's redraw): HEIC is off again in
    /// the app, as in build 119.
    @Test func heicIsOffInTheApp() {
        #expect(!LockThumb.heicOn)
    }

    /// CLA-368: the app's thumb (`LockThumb()`, the switch as built) sends build 119's bytes: the
    /// JPEG maker's own output, and no HEIC ask, so no second update per song.
    @Test func theAppThumbSendsBuild119sJPEG() throws {
        let image = try Self.photo()
        var thumb = LockThumb()
        let first = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0)
        #expect(first.data != nil && first.data == LockCardContent.thumbnail(of: image))
        #expect(first.encode == nil, "no HEIC is asked for")
        #expect(thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0.25).encode == nil)
    }

    /// The switch off: JPEG only, as in build 116: no HEIC is asked for, so no second update per song.
    @Test func heicOffSendsJPEGOnly() throws {
        let image = try Self.photo()
        var thumb = LockThumb(heic: false)
        let first = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0)
        #expect(first.data == LockCardContent.thumbnail(of: image))
        #expect(first.encode == nil, "no HEIC is asked for")
        #expect(thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0.25).encode == nil)
        let heic = try #require(LockCardContent.heicThumbnail(of: image))
        #expect(!thumb.landed(id: "a", .made(heic), ms: 240).changed, "nothing lands, so no second update")
        #expect(thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0.5).data == first.data)
    }

    /// With HEIC off, a song whose JPEG does not fit has no cover, as in build 116, and asks for nothing.
    @Test func heicOffAsksNothingWhenNoJPEGFits() throws {
        let image = try Self.photo()
        var thumb = LockThumb(jpeg: { _ in nil }, heic: false)
        let first = thumb.take(id: "a", small: image, large: nil, smallLoading: false, at: 0)
        #expect(first.data == nil && first.encode == nil)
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
        // Inside the 50 pt cover at 9, 9: left side, 40 % down, the red sky.
        let wc = try #require(w.colorAt(x: 2 * 16, y: 2 * 29))
        #expect(wc.redComponent > wc.blueComponent + 0.15, "watch cover \(wc)")
        let lock = ImageRenderer(content: LockCard(content: content, still: content.at)
            .frame(width: LockCard.size.width, height: LockCard.size.height))
        lock.scale = 2
        _ = try #require(lock.cgImage)
    }

    // MARK: CLA-359 way B: the watch card redraws a HEIC cover

    /// The `.small` card never gets the raw HEIC decode: a plain owned bitmap, sRGB, 8 bits per
    /// component, no alpha, at the encoded pixel size.
    @Test func theWatchCoverOfAHEICIsAPlainBitmap() throws {
        let heic = try #require(LockCardContent.heicThumbnail(of: try Self.photo()))
        let content = Self.content(heic.data)
        #expect(content.coverIsHEIC)
        let image = try #require(content.plainCoverImage)
        // For the CTO: the raw decode's form on this Mac (on macOS CI it already passes the checks
        // below; the iPhone's hardware decode may differ, which only his watch shows).
        if let raw = content.coverImage {
            print("CLA-359 way B: raw HEIC decode \(raw.colorSpace?.name as String? ?? "-"), \(raw.bitsPerComponent) bpc, "
                + "\(raw.bitsPerPixel) bpp, alpha \(raw.alphaInfo.rawValue), row \(raw.bytesPerRow); redrawn "
                + "\(image.colorSpace?.name as String? ?? "-"), \(image.bitsPerComponent) bpc, \(image.bitsPerPixel) bpp, "
                + "alpha \(image.alphaInfo.rawValue), row \(image.bytesPerRow)")
        }
        #expect(image.colorSpace?.name == CGColorSpace.sRGB)
        #expect(image.bitsPerComponent == 8 && image.bitsPerPixel == 32)
        #expect(image.alphaInfo == .noneSkipLast)
        #expect(image.width == heic.side && image.height == heic.side)
        // Its pixels are the cover's (the photo's red at the top left), not empty.
        let pixel = try #require(Self.rgb(of: image, x: 4, y: 4))
        #expect(pixel.r > 120 && pixel.g < 110, "red sky: \(pixel)")
    }

    /// A JPEG cover on the watch card is today's image, untouched (the proven path).
    @Test func theWatchCoverOfAJPEGIsTodaysImage() throws {
        let jpeg = try #require(LockCardContent.thumbnail(of: try Self.photo()))
        let content = Self.content(jpeg)
        #expect(!content.coverIsHEIC)
        let watch = try #require(content.plainCoverImage), today = try #require(content.coverImage)
        #expect(watch.width == today.width && watch.height == today.height)
        #expect(watch.bitsPerComponent == today.bitsPerComponent && watch.bitsPerPixel == today.bitsPerPixel)
        #expect(watch.alphaInfo == today.alphaInfo && watch.colorSpace?.name == today.colorSpace?.name)
        #expect(watch.dataProvider?.data.map { $0 as Data } == today.dataProvider?.data.map { $0 as Data })
    }

    /// CLA-368: the lock card, the expanded island and the watch card draw `coverImage` as in
    /// build 119, for any cover: the redraw (`plainCoverImage`, `card(sharp:)`) stays in the code,
    /// off, and no view takes it. A sharp file still wins on the lock card and island.
    @Test @MainActor func theCardsDrawTheBuild119Cover() throws {  // LockIslandCover is a view
        let photo = try Self.photo()
        let heic = Self.content(try #require(LockCardContent.heicThumbnail(of: photo)).data)
        let jpeg = Self.content(try #require(LockCardContent.thumbnail(of: photo)))
        func bytes(_ image: CGImage?) -> Data? { image?.dataProvider?.data.map { $0 as Data } }
        #expect(bytes(LockIslandCover(content: jpeg).image) == bytes(jpeg.coverImage))
        #expect(bytes(LockIslandCover(content: heic).image) == bytes(heic.coverImage), "not the redraw")
        #expect(LockIslandCover(content: jpeg, sharpCover: photo).image === photo)
        // The kept redraw itself, still tested while it is off.
        #expect(bytes(heic.card(sharp: nil)) == bytes(heic.plainCoverImage))
        #expect(heic.card(sharp: photo) === photo)
    }

    /// His log says which cover the card got: "heic redrawn" or "jpeg".
    @Test func theThumbnailLineNamesThePath() throws {
        let image = try Self.photo()
        let heic = try #require(LockCardContent.heicThumbnail(of: image))
        #expect(heic.line(ms: 5).hasPrefix("lock card thumbnail: heic redrawn, \(heic.side) px, "))
        let jpeg = try #require(LockCardContent.jpegThumbnail(of: image))
        #expect(jpeg.line(ms: 5).hasPrefix("lock card thumbnail: jpeg, \(jpeg.side) px, "))
    }

    /// The red, green and blue of one pixel, read through an sRGB 8-bit context.
    static func rgb(of image: CGImage, x: Int, y: Int) -> (r: Int, g: Int, b: Int)? {
        var bytes = [UInt8](repeating: 0, count: 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]))
    }

    // MARK: Pictures for the CTO: the watch card, built JPEG vs HEIC

    /// `cla359-watch-<watch>[-1x].png`: built (today's JPEG) and HEIC side by side, 45 mm and Ultra.
    @MainActor @Test func picturesOfTheWatchCardBuiltAndHEIC() throws {
        let source = try Self.photo()
        let jpeg = try #require(LockCardContent.jpegThumbnail(of: source))
        let heic = try #require(LockCardContent.heicThumbnail(of: source))
        print("CLA-359 picture: built \(jpeg.line(ms: 0)); new \(heic.line(ms: 0))")
        let shots = [("built JPEG", jpeg), ("HEIC", heic)]
        for (watch, canvas) in [("45mm", CGSize(width: 184, height: 80.5)), ("ultra", CGSize(width: 191, height: 81.5))] {
            for scale in [2, 1] {
                let row = HStack(spacing: 6) {
                    ForEach(shots, id: \.0) { shot in
                        LockWatchCard(content: LockCardContent(title: shot.0, artist: "\(shot.1.side) px, \(shot.1.data.count) bytes",
                                                               album: "Live at the Hall", position: 1, count: 1, playing: true,
                                                               elapsed: 0, duration: 200, at: Date(timeIntervalSinceReferenceDate: 0),
                                                               cover: shot.1.data))
                            .frame(width: canvas.width, height: canvas.height)
                    }
                }
                .padding(6).background(Color.white)
                let renderer = ImageRenderer(content: row)
                renderer.scale = CGFloat(scale)
                let image = try #require(renderer.cgImage)
                if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
                   let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                    try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("cla359-watch-\(watch)\(scale == 1 ? "-1x" : "").png"))
                }
            }
        }
    }
}
