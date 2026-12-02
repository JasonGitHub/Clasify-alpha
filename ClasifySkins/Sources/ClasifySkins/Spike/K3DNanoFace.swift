#if os(macOS)  // CLA-202: Mac only (the 3D device)
import CoreGraphics
import SwiftUI

extension K3DTry {
    /// CLA-196: the 3D nano at rest (front, no tilt, the switch's color), drawn once at 2x by the
    /// one renderer, for the 2D nano's body. It is drawn before any screen picture is in the
    /// renderer (the 2D nano's first draw makes it), so it has the nano's own LCD only, which
    /// the live screen covers. Nil with the switch off or with no Metal.
    @MainActor static let picture: CGImage? = {
        guard nano != nil, let renderer = K3DRenderer.shared,
              let bytes = renderer.image(K3DPose(black: black(false)), screen: nil, size: size, scale: 2)
        else { return nil }
        return image(bytes, width: Int(size.width) * 2, height: Int(size.height) * 2)
    }()

    /// The renderer's BGRA bytes, premultiplied, as an image.
    static func image(_ bytes: [UInt8], width: Int, height: Int) -> CGImage? {
        var copy = bytes
        return copy.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage()
        }
    }
}

/// CLA-196: the 2D nano's body: the 3D nano's picture at rest, and the same drop shadow as the
/// classic's (`PocketSkin`'s `Bodies`) round the nano's corner.
struct NanoBody: View {
    /// The drop shadow shows: not while the 3D flip draws it.
    let shadow: Bool

    var body: some View {
        let size = K3DTry.size, radius = K3DTry.body.radius
        ZStack {
            if shadow {
                RoundedRectangle(cornerRadius: radius).fill(Color.black).padding(.top, PocketSkin.shadowDrop)
                    .shadow(color: PocketSkin.shadowColor(K3DTry.black(false) ? 1 : 0), radius: 20, y: 20)
            }
            if let picture = K3DTry.picture {
                Image(decorative: picture, scale: 2)
            } else {
                RoundedRectangle(cornerRadius: radius).fill(Color(hex: 0xe6e8ea))  // no Metal: a plain body
            }
        }
        .frame(width: size.width, height: size.height)
    }
}
#endif
