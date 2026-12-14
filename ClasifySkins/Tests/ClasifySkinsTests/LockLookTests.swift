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
    @Test func theOffColorsAreTheFormulaOfTheOnColors() throws {
        func formula(_ hex: UInt32) -> (r: Int, g: Int, b: Int) {
            (Int(LockDim.table[Int(hex >> 16 & 0xff)]), Int(LockDim.table[Int(hex >> 8 & 0xff)]), Int(LockDim.table[Int(hex & 0xff)]))
        }
        func near(_ a: (r: Int, g: Int, b: Int), _ b: (r: Int, g: Int, b: Int)) -> Bool {
            abs(a.r - b.r) <= 1 && abs(a.g - b.g) <= 1 && abs(a.b - b.b) <= 1
        }
        let off = LockLook(off: true, screen: .white)
        #expect(near(srgb(off.title), formula(0x000000)))
        #expect(near(srgb(off.artist), formula(0x1e1e1e)))
        #expect(near(srgb(off.position), formula(0x292929)))
        #expect(near(srgb(off.barFill), formula(0x6993c5)))
        #expect(formula(0xffffff) == (0x50, 0x50, 0x50) && formula(0xf0f1f3) == (0x47, 0x48, 0x49))  // White glass
        #expect(formula(0xf4f8fb) == (0x49, 0x4c, 0x4d) && formula(0xd6e2ec) == (0x3a, 0x40, 0x45))  // Blue glass
        // The cover: each pixel through the same table.
        let white = try #require(Self.plainCover(0xffffff, stripes: 0xffffff))
        let dim = try #require(LockDim.image(white))
        #expect(try srgbPixel(dim, 5, 5) == (0x50, 0x50, 0x50))
    }

    /// A card sent before CLA-310 has no `screen`: it still decodes, and shows White.
    @Test func aLockStateWithNoScreenDecodes() throws {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(lockContent()))
        var json = try #require(object as? [String: Any])
        json["screen"] = nil
        let old = try JSONDecoder().decode(LockCardContent.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.screen == nil)
        var blue = lockContent()
        blue.screen = .blue
        #expect(try JSONDecoder().decode(LockCardContent.self, from: JSONEncoder().encode(blue)).screen == .blue)
    }

    @Test func theLockCardFollowsTheScreenAndDims() throws {
        let light = try #require(Self.plainCover(0xf2e6c8, stripes: 0xffffff))
        let dark = try #require(Self.plainCover(0x1b2436, stripes: 0x34405a))
        let covers: [(String, CGImage?)] = [("light", light), ("dark", dark), ("notes", nil)]
        for (width, phone) in [(408, "pro-max"), (343, "se")] {
            for scale in [1, 2] {
                for off in [false, true] {
                    for screen in [ScreenGlass.white, .blue] {
                        for (coverName, cover) in covers {
                            for playing in [true, false] {
                                var content = lockContent(playing: playing)
                                content.screen = screen
                                let name = "\(phone)-\(scale)x-\(off ? "off" : "on")-\(screen == .white ? "white" : "blue")-\(coverName)-\(playing ? "playing" : "paused")"
                                let card = LockCard(content: content, sharpCover: cover, still: Self.lockAt)
                                    .frame(width: CGFloat(width), height: LockCard.size.height)
                                    .environment(\.isLuminanceReduced, off)
                                let renderer = ImageRenderer(content: card)
                                renderer.scale = CGFloat(scale)
                                let image = try #require(renderer.cgImage)
                                let bitmap = NSBitmapImageRep(cgImage: image)
                                if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
                                   let png = bitmap.representation(using: .png, properties: [:]) {
                                    try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("lock-310-\(name).png"))
                                }
                                // The screen above the title: lit On, dim Off.
                                let level = try srgbPixel(image, (width - 151) * scale, 30 * scale).g
                                #expect(off ? (50...90).contains(level) : level > 200, "\(name): screen \(level)")
                            }
                        }
                    }
                }
            }
        }
    }
}
