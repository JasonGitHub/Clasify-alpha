import AppKit
import ClasifyCore
import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-351: the lock card on the Apple Watch (`.small`), a plain dark card. Its size rule for
/// every watch, the text block centered on the cover in real font boxes, and real-size pictures
/// (1x and 2x) of every spec state for Designer 2's MATCH: `watch-card-<watch>-<state>[-1x].png`
/// in `SNAPSHOT_DIR`.
extension PocketSnapshotTests {
    /// Apple's Smart Stack canvases (points), smallest first.
    static let watchCanvases: [(String, CGSize)] = [
        ("40mm", CGSize(width: 152, height: 69.5)), ("41mm", CGSize(width: 165, height: 72.5)),
        ("42mm", CGSize(width: 176, height: 72.5)), ("44mm", CGSize(width: 173, height: 76.5)),
        ("45mm", CGSize(width: 184, height: 80.5)), ("46mm", CGSize(width: 194, height: 80.5)),
        ("ultra", CGSize(width: 191, height: 81.5)), ("ultra3", CGSize(width: 198, height: 81.5)),
    ]

    /// Under 78 high, everything scales by height / 81.5; the text gets the extra width.

    /// The lines stack in real bold Helvetica Neue boxes, and the block's middle is the cover's
    /// middle, with 3 lines and with 2 (no album), on every watch.

    /// The tint behind the card is the gradient's bottom, awake and wrist down.

    /// A dark cover (#303030 with a lighter band), for the wrist-down picture.
    static func darkCover() -> CGImage? {
        let side = 600
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(srgbRed: 0.19, green: 0.19, blue: 0.19, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.setFillColor(CGColor(srgbRed: 0.35, green: 0.3, blue: 0.45, alpha: 1))
        context.fill(CGRect(x: 0, y: side / 3, width: side, height: side / 6))
        return context.makeImage()
    }

    @discardableResult
    func renderWatch(_ content: LockCardContent, _ watch: String, _ name: String, off: Bool = false) throws -> CGImage {
        let canvas = try #require(Self.watchCanvases.first { $0.0 == watch }?.1)
        var shot: CGImage?
        for scale in [2, 1] {
            let card = LockWatchCard(content: content)
                .frame(width: canvas.width, height: canvas.height)
                .environment(\.isLuminanceReduced, off)
            let renderer = ImageRenderer(content: card)
            renderer.scale = CGFloat(scale)
            let image = try #require(renderer.cgImage)
            #expect(image.width == Int(canvas.width) * scale, "\(name): width")
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
               let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                let file = "watch-card-\(watch)-\(name)\(scale == 1 ? "-1x" : "").png"
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(file))
            }
            if scale == 2 { shot = image }
        }
        return try #require(shot)
    }

    /// The brightest green level in a 2x box (points), read in sRGB.
    func brightest(_ image: CGImage, x: ClosedRange<Int>, y: ClosedRange<Int>) throws -> Int {
        var top = 0
        for px in stride(from: x.lowerBound * 2, through: x.upperBound * 2, by: 1) {
            for py in stride(from: y.lowerBound * 2, through: y.upperBound * 2, by: 2) {
                top = max(top, try srgbPixel(image, px, py).g)
            }
        }
        return top
    }

    /// The MATCH pictures (spec "States to picture"), with spot checks: the background's top,
    /// the cover's middle, and the title's brightest pixel, awake and wrist down.
}
