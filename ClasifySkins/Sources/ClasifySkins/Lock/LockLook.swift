import Accelerate
import ClasifyCore
import CoreGraphics
import SwiftUI

/// CLA-310 (Jason 18:31 JST 12-14): the lock card's colors. On: as built, with the screen in
/// the Screen setting's glass. Off (the lock screen is dim, `isLuminanceReduced`): the spec's
/// tables (design-review/iphone-cx/lock-card/lock-card-standby-build-spec.md). Layout, sizes and
/// fonts are the same in both.
struct LockLook {
    let off: Bool
    let glass: LinearGradient
    let title: Color, artist: Color, position: Color, time: Color
    let barFill: Color, barTrack: Color
    let body: Color, edge: Color
    let ringTop: Color, ringBottom: Color, ringLine: Color, keys: Color

    init(off: Bool, screen: ScreenGlass) {
        self.off = off
        let white = screen == .white
        if off {
            glass = white ? .vertical(Color(hex: 0x505050), Color(hex: 0x474849)) : .vertical(Color(hex: 0x494c4d), Color(hex: 0x3a4045))
            (title, artist, position, time) = (Color(hex: 0x191919), Color(hex: 0x191919), Color(hex: 0x1a1a1a), Color(hex: 0x191919))
            (barFill, barTrack) = (Color(hex: 0x1c2232), Color(hex: white ? 0x3b3b3c : 0x34373a))
            (body, edge) = (Color(hex: 0x101010), Color(hex: 0x161616))
            (ringTop, ringBottom, ringLine, keys) = (Color(hex: 0x242424), Color(hex: 0x1d1d1d), .white.opacity(0.03), Color(hex: 0x5c5c5c))
        } else {
            glass = Pocket.glass(screen)
            (title, artist, position, time) = (.black, Color(hex: 0x1e1e1e), Color(hex: 0x292929), .black)
            // `LockCard.barTint`, `.barTrack` and `.body` (main actor; the same values).
            (barFill, barTrack) = (Color(hex: 0x6993c5), Color(.sRGB, red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.24))
            (body, edge) = (Color(hex: 0x1c1c1c), Color(hex: 0x2a2a2a))
            (ringTop, ringBottom, ringLine, keys) = (Color(hex: 0x3c3c3c), Color(hex: 0x303030), .white.opacity(0.06), Color(hex: 0x999999))
        }
    }
}

/// CLA-310: the Off formula, for the cover and the notes placeholder: each sRGB channel c goes
/// to toSRGB(0.010 + 0.07 * toLinear(c)^2).
enum LockDim {
    static func channel(_ c: Double) -> Double {
        let linear = c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        let out = 0.010 + 0.07 * linear * linear
        return out <= 0.0031308 ? 12.92 * out : 1.055 * pow(out, 1 / 2.4) - 0.055
    }

    /// The formula for each 8-bit channel value, built once.
    static let table: [UInt8] = (0..<256).map { UInt8((channel(Double($0) / 255) * 255).rounded()) }

    /// A color through the formula.
    static func color(_ hex: UInt32) -> Color {
        Color(hex: UInt32(table[Int(hex >> 16 & 0xff)]) << 16 | UInt32(table[Int(hex >> 8 & 0xff)]) << 8 | UInt32(table[Int(hex & 0xff)]))
    }

    /// Each pixel of `image` through the formula, in an sRGB copy. The card's covers are at
    /// most 252 x 252 (`LockCoverFile.side`), about 64 000 pixels; Keep Screen On's dark screen
    /// (CLA-226) is about 1.3 million at the Pro Max's 3x, so the table runs in vImage.
    static func image(_ image: CGImage) -> CGImage? {
        let w = image.width, h = image.height
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = context.data else { return nil }
        // In place, bytes R, G, B, X: the same table for the first three, the fourth as it is.
        let buffer = vImage_Buffer(data: data, height: vImagePixelCount(h), width: vImagePixelCount(w), rowBytes: context.bytesPerRow)
        let error = Self.table.withUnsafeBufferPointer { table in
            withUnsafePointer(to: buffer) { pixels in
                vImageTableLookUp_ARGB8888(pixels, pixels, table.baseAddress, table.baseAddress, table.baseAddress, nil,
                                           vImage_Flags(kvImageNoFlags))
            }
        }
        guard error == kvImageNoError else { return nil }
        return context.makeImage()
    }
}
