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


    /// Error -16994 and the like: the encoder gives nil, so there is no HEIC thumbnail.

    /// Sizes that do not fall with quality: the measured bytes decide, not the order.

    // MARK: The race rule (LockThumb)



    /// A failed encode keeps the JPEG, and no more HEIC is tried in this run.

    /// CTO on #966: a cover too detailed for the budget is not an encoder fault. HEIC stays on.

    /// CTO on #966 (the CLA-354 case): no JPEG step fits, so HEIC is tried; the card has no cover
    /// until it lands, as today, and then gets it. Asked once per song, not on every tick.

    /// A song with no JPEG whose HEIC did not fit either is not encoded again on every tick.

    // MARK: CLA-362: the switch

    /// CLA-368 (build 121: the watch cover all black with way B's redraw): HEIC is off again in
    /// the app, as in build 119.

    /// CLA-368: the app's thumb (`LockThumb()`, the switch as built) sends build 119's bytes: the
    /// JPEG maker's own output, and no HEIC ask, so no second update per song.

    /// The switch off: JPEG only, as in build 116: no HEIC is asked for, so no second update per song.

    /// With HEIC off, a song whose JPEG does not fit has no cover, as in build 116, and asks for nothing.

    // MARK: Every reader decodes HEIC

    static func content(_ cover: Data) -> LockCardContent {
        LockCardContent(title: "Song", artist: "Artist", album: "Album", position: 3, count: 10, playing: true,
                        elapsed: 67, duration: 222, at: Date(timeIntervalSinceReferenceDate: 800_000_000), cover: cover)
    }


    /// The watch card (and CarPlay's `.small`, the same view) and the lock card draw the HEIC cover,
    /// not the light notes placeholder: the cover's middle is the photo's dark red, not light grey.

    // MARK: CLA-359 way B: the watch card redraws a HEIC cover

    /// The `.small` card never gets the raw HEIC decode: a plain owned bitmap, sRGB, 8 bits per
    /// component, no alpha, at the encoded pixel size.

    /// A JPEG cover on the watch card is today's image, untouched (the proven path).

    /// CLA-368: the lock card, the expanded island and the watch card draw `coverImage` as in
    /// build 119, for any cover: the redraw (`plainCoverImage`, `card(sharp:)`) stays in the code,
    /// off, and no view takes it. A sharp file still wins on the lock card and island.

    /// His log says which cover the card got: "heic redrawn" or "jpeg".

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
}
