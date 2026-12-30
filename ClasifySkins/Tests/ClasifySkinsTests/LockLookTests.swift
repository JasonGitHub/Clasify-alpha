import AppKit
import ClasifyCore
import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-310: the lock card follows the Screen setting, and draws its Off look when the lock
/// screen is dim. Pictures at real size (1x and 2x) for Designer 2's MATCH:
/// `lock-310-<phone>-<scale>x-<on|off>-<white|blue>-<cover>-<playing|paused>.png`.
extension PocketSnapshotTests {
    /// A square cover of one color with lighter stripes.
    static func plainCover(_ base: UInt32, stripes: UInt32) -> CGImage? {
        let side = LockCoverFile.side
        func color(_ hex: UInt32) -> CGColor {
            CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: 1)
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.setFillColor(color(base))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.setFillColor(color(stripes))
        for x in stride(from: 0, to: side, by: 36) { context.fill(CGRect(x: x, y: 0, width: 12, height: side)) }
        return context.makeImage()
    }

    /// A pixel as 8-bit sRGB, as the PNG stores it: `NSBitmapImageRep.colorAt` reads the
    /// renderer's own color space (#505050 came back as 99 there).
    func srgbPixel(_ image: CGImage, _ x: Int, _ y: Int) throws -> (r: Int, g: Int, b: Int) {
        var bytes = [UInt8](repeating: 0, count: 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            // Moves the picture so its pixel (x, y), counted from the top, lands on the one pixel.
            context.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
        }
        return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]))
    }

    func srgb(_ color: Color) -> (r: Int, g: Int, b: Int) {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .clear
        return (Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }

    /// The Off screen colors in the spec's table are the formula's values for the On colors.

    /// A card sent before CLA-310 has no `screen`: it still decodes, and shows White.

}
