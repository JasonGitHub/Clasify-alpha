import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408: the metal builds' black screen border (body-build-spec.md: pure black, 5 points
/// outside the screen, 11 point corners), and the first run's opening on a metal shell (black,
/// then on with the screen). The shell here is plain white, so these tests do not need the metal.
@Suite @MainActor struct BlackBorderTests {
    static let field = CGSize(width: 120, height: 100), screen = CGRect(x: 20, y: 20, width: 80, height: 60)
    static let scale = 4

    /// Draws `view` on the field, at `time` of an opening that started at 100 (nil: no opening).
    func render(_ view: some View, at time: Double? = nil) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view
            .environment(\.firstRunOpening, time == nil ? nil : FirstRunOpening(from: 100))
            .environment(\.animationTime, 100 + (time ?? 0))
            .frame(width: Self.field.width, height: Self.field.height, alignment: .topLeading))
        renderer.scale = CGFloat(Self.scale)
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    /// The mean of r, g and b (0-255) at a point.
    func level(_ b: NSBitmapImageRep, _ x: CGFloat, _ y: CGFloat) throws -> Int {
        let c = try #require(b.colorAt(x: Int(x * CGFloat(Self.scale)), y: Int(y * CGFloat(Self.scale)))?.usingColorSpace(.sRGB))
        return Int(((c.redComponent + c.greenComponent + c.blueComponent) / 3 * 255).rounded())
    }


    /// The black border does not move the screen: inside its rectangle a metal build and Invisible
    /// are the same pixels, on every phone.

    /// The metal is black until the screen starts to come on, then takes the same share of its
    /// light as the screen (`Opening.cover`), and is whole at the end. The black shell has no cover.

    /// The border stays pure black in every frame while the metal comes on. The built frame keeps
    /// its own fade.

    /// The whole phone's first run on each metal build: the shell is black before the screen comes
    /// on. The frames are for Designer 2's look: `first-run-pro-max-<build>-<time>s@3x.png`.
}
