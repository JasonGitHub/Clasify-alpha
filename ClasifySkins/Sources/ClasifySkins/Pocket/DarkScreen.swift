import SwiftUI

/// CLA-226 (Jason 21:31 JST 12-14): Keep Screen On's dark state (`AppState.backlightDark`), the
/// iPhone only. The myPod screen shows in the backlight-off look: every pixel of the screen
/// (colors, gradients, text edges, covers) through the lock card's formula (`LockDim`, #849),
/// in linear light. The body, the bezel and the wheel are outside it and do not change.
/// How: the screen is drawn again with `ImageRenderer` and each pixel goes through the formula,
/// shown over the live screen; it fades in over 0.7 s and out over 0.3 s. While dark it is drawn
/// again once a second and on each change of the state, so moving parts move once a second.
struct DarkScreen<Content: View>: View {
    let dark: Bool
    @ViewBuilder let content: Content
    /// The screen's own environment, so the copy draws the same covers, measures and time.
    @Environment(\.self) private var environment
    @Environment(\.displayScale) private var scale

    static var fadeIn: Double { 0.7 }
    static var fadeOut: Double { 0.3 }

    var body: some View {
        content.overlay {
            ZStack {
                if dark {
                    GeometryReader { geo in
                        let phase = Self.phase(of: geo.frame(in: .global).origin, scale: scale)
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            if let image = Self.dimmed(content, environment, size: geo.size, scale: scale, phase: phase) {
                                // The copy's pixels on the display's pixels: no resampling.
                                Image(decorative: image, scale: scale).offset(x: -phase.x, y: -phase.y)
                            } else {
                                Color.black
                            }
                        }
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: dark ? Self.fadeIn : Self.fadeOut), value: dark)
            .allowsHitTesting(false)
        }
    }

    /// How far the screen's top left lies past a whole pixel, in points (SE: 20.8 points at 2x
    /// is 41.6 pixels, so 0.3 points). The copy is drawn that far in, then laid that far back.
    static func phase(of origin: CGPoint, scale: CGFloat) -> CGPoint {
        func part(_ v: CGFloat) -> CGFloat { (v * scale - (v * scale).rounded(.down)) / scale }
        return scale > 0 ? CGPoint(x: part(origin.x), y: part(origin.y)) : .zero
    }

    /// `content` at `size` points and `scale`, moved in by `phase`, each pixel through `LockDim`.
    @MainActor static func dimmed(_ content: Content, _ environment: EnvironmentValues, size: CGSize, scale: CGFloat,
                                  phase: CGPoint = .zero) -> CGImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let renderer = ImageRenderer(content: content.environment(\.self, environment)
            .frame(width: size.width, height: size.height)
            .offset(x: phase.x, y: phase.y)
            .frame(width: size.width + phase.x, height: size.height + phase.y, alignment: .topLeading))
        renderer.scale = scale
        return renderer.cgImage.flatMap(LockDim.image)
    }
}
