import SwiftUI

/// CLA-226 (Jason 21:31 JST 12-14): Keep Screen On's dark state (`AppState.backlightDark`), the
/// iPhone only. The myPod screen shows in the backlight-off look: every pixel of the screen
/// (colors, gradients, text edges, covers) through the lock card's formula (`LockDim`, #849),
/// in linear light. The body, the bezel and the wheel are outside it and do not change.
/// How: the screen is drawn again with `ImageRenderer` and each pixel goes through the formula,
/// shown over the live screen; it fades in over 0.7 s and out over 0.3 s. While dark it is drawn
/// again once a second and on each change of the state, so moving parts move once a second.
/// Scrolling text (titles) holds at its start while dark: each copy is new, so its own clock
/// starts again. The main menu's covers (and the Playlists panel's) hold still at the moment the
/// screen went dark (`mainArtHeldAt`, Jason 01:23 JST 12-15); the live ones underneath go on, so
/// they show where they are when the screen lights.
struct DarkScreen<Content: View>: View {
    let dark: Bool
    @ViewBuilder let content: Content

    static var fadeIn: Double { 0.7 }
    static var fadeOut: Double { 0.3 }

    var body: some View {
        content.overlay {
            ZStack {
                if dark {
                    DarkCopy(content: content).transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: dark ? Self.fadeIn : Self.fadeOut), value: dark)
            .allowsHitTesting(false)
        }
    }

    /// The display's pixels in the screen's own points, and how far the screen's top left lies
    /// past a whole pixel, in the screen's points. The phone draws the screen at its unit size
    /// and scales it up (`PhoneBody`, Pro Max about 1.3), so a copy drawn at the display scale
    /// alone would be stretched. The copy is drawn that far in, then laid that far back.
    static func grid(_ global: CGRect, size: CGSize, scale: CGFloat) -> (pixels: CGFloat, phase: CGPoint) {
        guard scale > 0, size.width > 0, global.width > 0 else { return (max(scale, 1), .zero) }
        // #1267 way B: the album screen drawn a quarter turn (`InnerTurnFrame`) has a global box
        // with its sides swapped (669 x 951 for a 951 x 669 screen); the area ratio gives the
        // same scale for a turned screen as for an upright one.
        let pixels = scale * ((global.width * global.height) / (size.width * size.height)).squareRoot()
        func part(_ v: CGFloat) -> CGFloat { (v * scale - (v * scale).rounded(.down)) / pixels }
        return (pixels, CGPoint(x: part(global.minX), y: part(global.minY)))
    }

    /// `content` at `size` points and `scale`, moved in by `phase`, each pixel through `LockDim`.
    /// `held`: the time the main menu's covers are drawn at (`mainArtHeldAt`).
    @MainActor static func dimmed(_ content: Content, _ environment: EnvironmentValues, size: CGSize, scale: CGFloat,
                                  phase: CGPoint = .zero, held: Double? = nil) -> CGImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        // `pocketSnapshot`: views that the platform draws (the main menu's panning covers, a
        // UIKit view) draw the same frame in SwiftUI, which `ImageRenderer` can draw (Codex on #857).
        // Set in the copied environment: an outer `.environment` would lose to `\.self`.
        var environment = environment
        environment.pocketSnapshot = true
        environment.mainArtHeldAt = held
        let renderer = ImageRenderer(content: content.environment(\.self, environment)
            .frame(width: size.width, height: size.height)
            .offset(x: phase.x, y: phase.y)
            .frame(width: size.width + phase.x, height: size.height + phase.y, alignment: .topLeading))
        renderer.scale = scale
        return renderer.cgImage.flatMap(LockDim.image)
    }
}

/// The dark copy over the screen. Only while dark does it read the screen's environment.
private struct DarkCopy<Content: View>: View {
    let content: Content
    /// The screen's own environment, so the copy draws the same covers, measures and time.
    @Environment(\.self) private var environment
    @Environment(\.displayScale) private var scale
    /// When the screen went dark: the copy appears then (CLA-226, the main menu's covers hold here).
    @State private var darkSince = Date.timeIntervalSinceReferenceDate

    var body: some View {
        GeometryReader { geo in
            let (pixels, phase) = DarkScreen<Content>.grid(geo.frame(in: .global), size: geo.size, scale: scale)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                if let image = DarkScreen<Content>.dimmed(
                    content, environment, size: geo.size, scale: pixels, phase: phase, held: darkSince) {
                    // The copy's pixels on the display's pixels: no resampling.
                    Image(decorative: image, scale: pixels).offset(x: -phase.x, y: -phase.y)
                } else {
                    Color.black
                }
            }
        }
    }
}
