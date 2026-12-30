import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// iPhone first run version 2, spec section 3 (mock chip 6, `mock-chip6-app.js`: `paint`,
/// `__breath`, `__ring`, `PTW`, `hint`): the cool white light behind the center button, its soft
/// wrap on the button edge, the breath, and the Play hint on the main menu. Look only.
@Suite @MainActor struct FirstRunLightTests {
    func close(_ a: Double, _ b: Double, _ e: Double = 0.001) -> Bool { abs(a - b) < e }

    /// `__breath`: 4.3 s, 1.7 s in and 2.6 s out, both cosine eased; 0 before the start.

    /// `paint`: alpha = exp(-max(0, r - 38.5) / 5.6) x (1 - smoothstep((r - 50) / 15)), 0 from
    /// r 65 (mock points from the button centre, button 80.325).

    /// `__ring`: light opacity .42 + .58 v and reach .955 + .085 v, wrap .4 + .6 v; a .6 s fade
    /// in multiplies both. The Play hint (`hint`): (.3 + .7 v) x the same fade in.

    /// The light is drawn once, at a fixed radius: one image for all frames. Boosted 4x, its
    /// profile out from the button edge falls with no ring (no rise above 1 level), and it is 0
    /// from r 65.

    /// Over one breath at 60 fps, no ring of the drawn light steps more than 1 level beyond the
    /// smooth change of the float model in one frame: 8-bit levels must not jump together (a
    /// band). Each ring is the mean of its pixels (0.5 pt wide), so the fine noise of the drawn
    /// light, which moves a little with the reach, does not count; a band does.
    /// Only rings outside the button count: the button covers the light's flat middle.

    /// The Play hint's glow has fixed radii: only the white copy's opacity changes.

    /// CTO review (b, c): the Play glow is drawn once on the CPU as the mock's CSS
    /// `drop-shadow` chain (a Gaussian with deviation = the blur length; measured in Chromium),
    /// not with SwiftUI shadows, whose 8-bit tail showed rings at 4x contrast.

    /// The Play glow's picture ends in a smooth tail to 0 with no ring: at 4x contrast, going
    /// out from the label, no level rises more than the fine noise (4 x 1 level), and the
    /// picture's edge is 0.
}

/// Designer 2's MATCH pictures (spec "MATCH"): Pro Max 1x and 3x, the center hint at breath low
/// and high plus a 4x-contrast crop, and the Play hint low and high. The Mac look is unchanged.
@Suite @MainActor struct FirstRunLightPictures {
    static let proMax = CGSize(width: 440, height: 956)
    static let safe = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)

    func save(_ bitmap: NSBitmapImageRep, _ name: String) throws {
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("first-run-v2-\(name).png"))
        }
    }

    func render(_ state: AppState, at time: Double, scale: Int, _ name: String) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, Self.safe)
            .environment(\.animationTime, time)
            .frame(width: Self.proMax.width, height: Self.proMax.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(scale)
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        try save(bitmap, "\(name)@\(scale)x")
        return bitmap
    }

    /// A square around `c` (160 pt: the wheel's button), contrast x4 (levels times 4, clamped).
    func contrast(_ b: NSBitmapImageRep, around c: CGPoint, scale: Int, side points: Int = 160) throws -> NSBitmapImageRep {
        let image = try #require(b.cgImage)
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!, info = CGImageAlphaInfo.premultipliedLast.rawValue
        let context = try #require(CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                             space: space, bitmapInfo: info))
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let side = points * scale, x0 = Int(c.x) * scale - side / 2, y0 = Int(c.y) * scale - side / 2
        var out = [UInt8](repeating: 255, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let sx = x0 + x, sy = y0 + y  // rows in `bytes` run from the top, as the picture's
                guard sx >= 0, sx < w, sy >= 0, sy < h else { continue }
                for ch in 0..<3 { out[(y * side + x) * 4 + ch] = UInt8(min(255, Int(bytes[(sy * w + sx) * 4 + ch]) * 4)) }
            }
        }
        let made = try #require(CGContext(data: &out, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: space, bitmapInfo: info)?.makeImage())
        return NSBitmapImageRep(cgImage: made)
    }

}

/// Codex on #1017: with Reduce Motion the Play hint holds still at full, as the built glow did.
@Suite struct FirstRunLightReduceMotion {
}

/// CTO review (a): only the first run's Center hint (Hello) and the tour's wheel hints take the
/// new look. Jason (07:27 JST 12-18): the tour's MENU and Next hints get the same light and breath
/// as its Play hint. The Now Playing Play hint and the other hints keep the built look.
@Suite struct FirstRunLightCallSites {

}


/// The tour's Next hint lights Prev and Next. Their icons have the same size, so the drawn glow
/// is kept per label, not per size: each icon gets the glow of its own shape.
@Suite @MainActor struct HintGlowKeys {
    func bytes(_ image: CGImage?) -> Data? { image?.dataProvider?.data as Data? }

}

/// Designer 2's MATCH pictures for the tour's MENU and Next hints (Jason 07:27 JST 12-18: the same
/// light and breath as the Play hint): Pro Max 1x and 3x on Now Playing, breath low and high, and
/// a 4x-contrast crop around each label.
extension FirstRunLightPictures {
}

/// Build 129 on Jason's phone (08:32 JST 12-18): the white copy of the tour's MENU hint read
/// "ME…" over the grey MENU. The copy is laid out again by `ImageRenderer` in the on-screen
/// frame; a frame a hair narrower than the text's own width cut the word with an ellipsis. The
/// copy must keep the whole word whatever the frame's width.
@Suite @MainActor struct HintCopyFit {
    static let u: CGFloat = 1.37  // about the Pro Max wheel's points per mock unit
    var menu: some View {
        Text("MENU").font(.helvetica(ClickWheel.Flat.menuSize * Self.u, weight: .bold))
            .tracking(ClickWheel.Flat.menuTracking * Self.u)
    }

    /// The text's own size in points, to 1/3 point.
    func ideal() throws -> CGSize {
        let renderer = ImageRenderer(content: menu)
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return CGSize(width: CGFloat(image.width) / 3, height: CGFloat(image.height) / 3)
    }

    func ink(_ width: CGFloat, _ height: CGFloat) throws -> Double {
        let drawn = try #require(FirstRunLight.labelMask(size: CGSize(width: width, height: height), pad: 4, scale: 3, label: menu))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            let w = drawn.width, h = drawn.height
            var bytes = [UInt8](repeating: 0, count: w * h * 4)
            for i in 0..<w * h {
                let v = UInt8(min(255, drawn.mask[i] * 255)); bytes[i * 4] = v; bytes[i * 4 + 1] = v; bytes[i * 4 + 2] = v; bytes[i * 4 + 3] = 255
            }
            if let image = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                     space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage(),
               let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "hint-copy-menu-%.2fpt@3x.png", width)))
            }
        }
        return drawn.mask.reduce(0, +)
    }

}

/// The CTO's ask after build 129: the hint labels as the screen draws them (window read-back, not
/// `ImageRenderer`), MENU and Next on Now Playing and Play on the main menu, for the before and
/// after pictures. The white copy must sit on the label.
@MainActor @Suite(.serialized, .windowTurn) struct HintCopyWindow {
}
