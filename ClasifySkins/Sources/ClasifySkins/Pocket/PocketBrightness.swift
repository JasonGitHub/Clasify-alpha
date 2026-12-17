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
            SoftBar(fraction: Double(level) / 100).frame(width: 196)
            BrightnessSun(disc: 4.2, rays: 5.8...8.6, box: 19.2)
        }
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Brightness \(level) percent")
    }
}

/// A sun of the Brightness screen: a disc and 8 rays (1.5 wide, round ends), ink #1b1f24.
struct BrightnessSun: View {
    let disc: CGFloat
    let rays: ClosedRange<CGFloat>
    let box: CGFloat

    static let ink = Color(hex: 0x1b1f24)

    var body: some View {
        SwiftUI.Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            context.fill(Path(ellipseIn: CGRect(x: c.x - disc, y: c.y - disc, width: disc * 2, height: disc * 2)),
                         with: .color(Self.ink))
            var path = Path()
            for i in 0..<8 {
                let a = Double(i) * .pi / 4, dx = CGFloat(sin(a)), dy = CGFloat(-cos(a))
                path.move(to: CGPoint(x: c.x + dx * rays.lowerBound, y: c.y + dy * rays.lowerBound))
                path.addLine(to: CGPoint(x: c.x + dx * rays.upperBound, y: c.y + dy * rays.upperBound))
            }
            context.stroke(path, with: .color(Self.ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }
        .frame(width: box, height: box)
        .accessibilityHidden(true)
    }
}

/// CLA-360: the drawn screen at `AppState.screenDim`: black over the whole screen at 1 − dim.
/// A blend with black gives each pixel × dim in the space the screen is drawn and blended in
/// (sRGB), as CSS `brightness(dim)` in the mock. At full nothing is drawn, so the screen is
/// today's, pixel for pixel. It sits over everything the screen draws (toasts, the Cover Flow
/// flight, platform views) and under `DarkScreen`'s copy, which is drawn from it. No animation of
/// its own: it follows the wheel at once.
struct ScreenDim: View {
    let dim: Double
    /// CLA-366: not used yet (the failing test comes first).
    var fades = false

    var body: some View {
        if dim < 1 {
            Color.black.opacity(1 - max(dim, 0))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .transaction { $0.animation = nil }
        }
    }
}
