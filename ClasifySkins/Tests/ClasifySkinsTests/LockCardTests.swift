import AppKit
import ClasifyCore
import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-224: the lock screen card, drawn for Designer 2's MATCH (`lock-card-*.png` in
/// `SNAPSHOT_DIR`), and its content's 4 KB budget. The pictures draw the time and the bar
/// still, with the built bar: on the phone, the system's timer bar takes the bar's place.
extension PocketSnapshotTests {
    static let lockAt = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// A 600 pixel cover with stripes and a gradient, so its JPEG is not trivially small.
    static func busyCover() -> CGImage? {
        let side = 600
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(srgbRed: 0.85, green: 0.35, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        for i in stride(from: 0, to: side, by: 24) {
            context.setFillColor(CGColor(srgbRed: 0.95, green: 0.75, blue: 0.3, alpha: 0.5))
            context.fill(CGRect(x: i, y: 0, width: 8, height: side / 3))
        }
        return context.makeImage()
    }

    func lockContent(title: String = "Feel Good Inc.", playing: Bool = true, cover: Data? = nil) -> LockCardContent {
        LockCardContent(title: title, artist: "Gorillaz", album: "Demon Days", position: 3, count: 12,
                        playing: playing, elapsed: 67, duration: 222, at: Self.lockAt, cover: cover)
    }

    @discardableResult
    func renderLock(_ content: LockCardContent, _ name: String, width: Int = 361, scheme: ColorScheme = .light,
                    sharpCover: CGImage? = nil,
                    key: @escaping (LockCard.Key, AnyView) -> AnyView = { $1 }) throws -> Snapshot {
        let card = LockCard(content: content, sharpCover: sharpCover, still: Self.lockAt, key: key)
            .frame(width: CGFloat(width), height: LockCard.size.height)
            .environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: card)
        renderer.scale = CGFloat(Snapshot.scale)
        let image = try #require(renderer.cgImage)
        #expect(image.width == width * Snapshot.scale)
        #expect(image.height == Int(LockCard.size.height) * Snapshot.scale)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("lock-card-\(name).png"))
        }
        let shot = Snapshot(bitmap: bitmap)
        // The card is dark at its corner and at the wheel's center; the screen is lit above the
        // title (CLA-263: no title bar).
        #expect(shot.isDark(2, 2), "\(name): card")
        // The wheel is 122 at the right; the screen stretches between 12 and the wheel's gap.
        #expect(shot.isDark(width - 12 - 61, 75), "\(name): wheel center")
        #expect(shot.isLight(width - 151, 30), "\(name): screen")
        // The time bar's blue fill, 67 of 222 seconds in: the bar's middle is 11 + 5 above the
        // screen's bottom (CLA-263).
        #expect(shot.isBlue(55, 122), "\(name): bar fill")
        #expect(shot.isLight(width - 190, 122), "\(name): bar track")
        return shot
    }

    /// CLA-263 MATCH: the iPhone 16's card and the Pro Max's, whose screen is wider, in light
    /// and dark mode, playing and paused (`lock-card-<state>-<phone>-<mode>.png`).

    /// CLA-263 (Jason: "Why the corner feels rough"): the screen's edge is a filled #2a2a2a
    /// rounded rect, 12 points, with the glass inside it clipped at 10.5. Drawn at 8x, no pixel
    /// past the glass's rim is lighter than the edge, at all 4 corners (`lock-card-corners-8x.png`).

    /// CLA-240 step B: the card draws the sharp cover from the App Group file, here with no
    /// thumbnail at all (`lock-card-sharp-cover.png`), and the thumbnail when there is no file.

    /// CLA-240 step B: one cover file at a time, named by its cover ID, read back by that name.





    /// CLA-241: each key held, with the app's wheel press spot (`lock-card-pressed-<key>.png`, for
    /// Designer 2's MATCH). The ring beside the held key darkens; the center, the far key and the
    /// screen stay as they are.



}

/// CLA-224: the card's content is the song that plays now, as Now Playing shows it.
