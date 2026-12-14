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
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            if let image = Self.dimmed(content, environment, size: geo.size, scale: scale) {
                                Image(decorative: image, scale: scale)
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

    /// `content` at `size` points and `scale`, each pixel through `LockDim`.
    @MainActor static func dimmed(_ content: Content, _ environment: EnvironmentValues, size: CGSize, scale: CGFloat) -> CGImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let renderer = ImageRenderer(content: content.environment(\.self, environment).frame(width: size.width, height: size.height))
        renderer.scale = scale
        return renderer.cgImage.flatMap(LockDim.image)
    }
}
