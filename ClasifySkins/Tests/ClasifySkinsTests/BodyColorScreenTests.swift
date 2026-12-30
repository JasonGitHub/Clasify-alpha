import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408: the color screen's places, bars and marks (body-build-spec.md, "Color screen"), drawn
/// alone at 4x. Its pictures on each phone: `BodyMenuTests`.
@Suite @MainActor struct BodyColorScreenTests {
    static let blue = BodyColor(hue: 180, strength: 40, brightness: 40)

    /// The 0...255 bytes at a point under the title bar.
    struct Shot {
        let bitmap: NSBitmapImageRep

        func at(_ x: CGFloat, _ y: CGFloat) -> [Int] {
            let c = bitmap.colorAt(x: Int(x * 4), y: Int(y * 4))?.usingColorSpace(.sRGB) ?? .clear
            return [c.redComponent, c.greenComponent, c.blueComponent].map { Int(($0 * 255).rounded()) }
        }

        func isWhite(_ x: CGFloat, _ y: CGFloat) -> Bool { at(x, y).min() ?? 0 > 235 }
    }

    func draw(_ color: BodyColor, _ bar: BodyColorBar, measures: PocketMeasures = .phone, look: ScreenGlass = .dark) throws -> Shot {
        let palette = PocketPalette.set(look)
        let renderer = ImageRenderer(content: PocketBodyColor(color: color, bar: bar)
            .environment(\.pocketMeasures, measures).environment(\.pocketPalette, palette)
            .frame(width: 300, height: measures.screenHeight - 19).background(palette.glass.fill))
        renderer.scale = 4
        return Shot(bitmap: NSBitmapImageRep(cgImage: try #require(renderer.cgImage)))
    }


    /// The active bar has the diamond with its white line, the others the thin white mark, each at its value.



}
