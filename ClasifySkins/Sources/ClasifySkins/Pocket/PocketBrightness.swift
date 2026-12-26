import ClasifyCore
import SwiftUI

/// CLA-360 (Jason "ok" 14:46 JST 12-17, mock 2yJLKVkrVZBPxr6ycNGCPq): the iPhone's Brightness
/// screen. One bar in the built progress bar look (`SoftBar`), 196 units wide, between a small
/// and a large sun, 10 units from it, a little above the middle (10 units under it).
struct PocketBrightness: View {
    /// `AppState.brightness`, 0 to 100.
    let level: Int

    var body: some View {
        HStack(spacing: 10) {
            BrightnessSun(disc: 2.6, rays: 4.2...5.6, box: 13.2)
            // CLA-366: the fill glides to a new step, as the dim does (`ScreenDim.fade`). Only
            // this bar: the volume and song bars keep their jump.
            SoftBar(fraction: Double(level) / 100).frame(width: 196)
                .animation(ScreenDim.fade, value: level)
            BrightnessSun(disc: 4.2, rays: 5.8...8.6, box: 19.2)
        }
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Brightness \(level) percent")
    }
}

/// A sun of the Brightness screen: a disc and 8 rays (1.5 wide, round ends), ink `PocketPalette.sun`.
struct BrightnessSun: View {
    let disc: CGFloat
    let rays: ClosedRange<CGFloat>
    let box: CGFloat

    @Environment(\.pocketPalette) private var palette

    var body: some View {
        let ink = palette.sun
        SwiftUI.Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            context.fill(Path(ellipseIn: CGRect(x: c.x - disc, y: c.y - disc, width: disc * 2, height: disc * 2)),
                         with: .color(ink))
            var path = Path()
            for i in 0..<8 {
                let a = Double(i) * .pi / 4, dx = CGFloat(sin(a)), dy = CGFloat(-cos(a))
                path.move(to: CGPoint(x: c.x + dx * rays.lowerBound, y: c.y + dy * rays.lowerBound))
                path.addLine(to: CGPoint(x: c.x + dx * rays.upperBound, y: c.y + dy * rays.upperBound))
            }
            context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }
        .frame(width: box, height: box)
        .accessibilityHidden(true)
    }
}

/// CLA-360: the drawn screen at `AppState.screenDim`: black over the whole screen at 1 − dim.
/// A blend with black gives each pixel × dim in the space the screen is drawn and blended in
/// (sRGB), as CSS `brightness(dim)` in the mock. At full its opacity is 0, so the screen is
/// today's, pixel for pixel. It sits over everything the screen draws (toasts, the Cover Flow
/// flight, platform views) and under `DarkScreen`'s copy, which is drawn from it. The phone only.
///
/// CLA-366 (Jason "Sure" 18:28 JST 12-17): on the Brightness screen (`fades`) a new step fades
/// in over `fade`; a fast wheel turn adds each step to the fade under way, so it runs as one ramp.
/// Any other change (a screen slide, launch with a saved level) shows at once: the animation is
/// set here, on the overlay, so no outer animation reaches it.
struct ScreenDim: View {
    let dim: Double
    var fades = false

    /// The fade between two Brightness steps.
    @MainActor static var fade: Animation { .linear(duration: fadeLength) }
    /// Its length as shipped.
    static let shippedFadeLength = 0.15
    /// The length in use: `shippedFadeLength`. Only the fade tests set it (to 2 s), so a slow test
    /// runner still sees the fade under way. Internal, not a setting.
    @MainActor static var fadeLength = shippedFadeLength

    var body: some View {
        // Always drawn (opacity 0 at full), so a step to or from full fades too, with no insert.
        let fade = fades ? Self.fade : nil
        Color.black.opacity(1 - min(max(dim, 0), 1))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transaction { $0.animation = fade }
    }
}
