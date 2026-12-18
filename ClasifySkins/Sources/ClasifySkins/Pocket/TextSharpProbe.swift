import ClasifyCore
import SwiftUI

/// PROBE ONLY (branch claude/text-sharpness-probe, never for main). The iPhone app shows this
/// over the player, so the simulator job's screenshots (3 s and 10 s after the launch, 3x) show:
/// before 6 s, the real Now Playing (Dolby Atmos mark) as `PhoneBody` draws it; from 6 s, a grid
/// on white: each item drawn at its final size and the same item drawn at unit size under
/// `scaleEffect(look.scale)`, as `PhoneBody` does. Jason 12:57 JST 12-18: the mark looks sharper
/// than the text.
public struct TextSharpProbe: View {
    public init() {}

    let start = Date()

    /// Round 4. Strips of the real Now Playing (title bar to badge), with #1020's badge words
    /// as a shape: (1) Lossless, (2) Hi-Res Lossless, (3) Dolby Atmos. Below, a grid: left = at
    /// final size, right = at unit size under `scaleEffect(k)`: row 1 a plain Text (today), rows
    /// 2-4 through `SharpText` (font x k, a Layout reporting size / k, `scaleEffect(1/k)`).
    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            GeometryReader { geo in
                let cut: CGFloat = 260
                ZStack(alignment: .topLeading) {
                    strip(Self.nowPlaying(.lossless, title: "Clair de Lune"), size: geo.size, top: 0, height: cut)
                    strip(Self.nowPlaying(.hiResLossless, title: "Clair de Lune"), size: geo.size, top: 0, height: cut)
                        .offset(y: cut)
                    strip(Self.nowPlaying(.dolbyAtmos, title: "So What"), size: geo.size, top: 0, height: cut)
                        .offset(y: 2 * cut)
                    strip(Self.mainMenu, size: geo.size, top: 0, height: geo.size.height - 3 * cut)
                        .offset(y: 3 * cut)
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(TrakProbe.round7(k: geo.size.width * PhoneLook.screenShare / Pocket.screenWidth), id: \.self) {
                            Text($0).font(.system(size: 7, design: .monospaced)).foregroundStyle(.black)
                        }
                    }
                    .padding(4)
                    .background(Color.white)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .bottomLeading)
                }
            }
            .ignoresSafeArea()
        }
    }

    /// The part of the whole phone showing `state` from `top`, `height` points high.
    private func strip(_ state: AppState, size: CGSize, top: CGFloat, height: CGFloat) -> some View {
        PocketSkin(phoneState: state, send: { _ in })
            .frame(width: size.width, height: size.height)
            .offset(y: -top)
            .frame(width: size.width, height: height, alignment: .top)
            .clipped()
    }

    /// The main menu, for the list rows.
    static var mainMenu: AppState {
        var s = nowPlaying(.lossless, title: "Clair de Lune")
        s.stack = [Frame(screen: .main)]
        return s
    }

    /// Now Playing with one song and `badge`, no cover.
    static func nowPlaying(_ badge: AudioBadge, title: String) -> AppState {
        var s = AppState(platform: .phone)
        s.signedIn = true
        s.service = .appleMusic
        s.words = .appleMusic
        let tracks = (1...773).map { Track(id: "t\($0)", title: title, artist: "Esmé Quartet", duration: 344) }
        s.library = [Playlist(id: Playlist.libraryID, name: "Songs", tracks: tracks)]
        s.loadedTracks = [Playlist.libraryID]
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t615")
        s.audioReport = AudioBadgeReport(badge, track: "t615")
        s.isPlaying = true
        s.t = 100
        return s
    }

    static let ink = Color(hex: 0x292929)

    /// One row: the item at its final size (left), then the same item at unit size enlarged by
    /// `scale` (right, from x 200). `size` is the item's unit size.
    private func row<Content: View>(_ size: CGSize, scale: CGFloat, @ViewBuilder _ item: @escaping (CGFloat) -> Content) -> some View {
        HStack(alignment: .top, spacing: 0) {
            item(scale)
                .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
                .frame(width: 200, alignment: .topLeading)
            item(1)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
        }
        .frame(height: 40, alignment: .topLeading)
    }

}

/// PROBE ONLY: whether `PhoneBody` draws its screen at the final pixels (`SharpProbe`).
extension EnvironmentValues {
    @Entry var textSharpProbe = false
}

/// PROBE ONLY: the content drawn offscreen at `displayScale x scale`, so the later
/// `scaleEffect(scale)` maps one texture pixel to one screen pixel.
struct SharpProbe: ViewModifier {
    let on: Bool, scale: CGFloat
    @Environment(\.displayScale) private var displayScale

    func body(content: Content) -> some View {
        if on {
            content.drawingGroup().environment(\.displayScale, displayScale * scale)
        } else {
            content
        }
    }
}

/// PROBE ONLY: the content at `displayScale x scale` with no drawingGroup.
struct ScaleOnly: ViewModifier {
    let scale: CGFloat
    @Environment(\.displayScale) private var displayScale

    func body(content: Content) -> some View {
        content.environment(\.displayScale, displayScale * scale)
    }
}

#if canImport(UIKit)
import UIKit

/// PROBE ONLY: the phone screen, hosted in a `UIHostingController` whose display scale is the
/// screen's x `boost` when `on`, so its text layers keep the pixels the later `scaleEffect` needs.
struct SharpScreen<Content: View>: View {
    let on: Bool, boost: CGFloat, env: EnvironmentValues
    @ViewBuilder let content: () -> Content

    var body: some View {
        if on {
            HiResHost(boost: boost, env: env, content: content())
        } else {
            content()
        }
    }
}

/// PROBE ONLY: `content` in its own host at the screen's display scale x `boost`, with `env`.
struct HiResHost<Content: View>: UIViewControllerRepresentable {
    let boost: CGFloat, env: EnvironmentValues, content: Content

    func makeUIViewController(context: Context) -> UIHostingController<AnyView> {
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        update(host, screen: context.environment.displayScale)
        return host
    }

    func updateUIViewController(_ host: UIHostingController<AnyView>, context: Context) {
        update(host, screen: context.environment.displayScale)
    }

    private func update(_ host: UIHostingController<AnyView>, screen: CGFloat) {
        var values = env
        values.displayScale = screen * boost
        host.rootView = AnyView(content.environment(\.self, values))
        host.traitOverrides.displayScale = screen * boost
    }
}

/// PROBE ONLY: a Text in its own `UIHostingController` whose trait display scale is the screen's
/// x `boost`, so its layers keep `boost` times the pixels before the outer `scaleEffect`.
struct HiResText: UIViewControllerRepresentable {
    let text: String, size: CGFloat, boost: CGFloat

    func makeUIViewController(context: Context) -> UIHostingController<AnyView> {
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        host.view.backgroundColor = .clear
        update(host, screen: context.environment.displayScale)
        return host
    }

    func updateUIViewController(_ host: UIHostingController<AnyView>, context: Context) {
        update(host, screen: context.environment.displayScale)
    }

    private func update(_ host: UIHostingController<AnyView>, screen: CGFloat) {
        host.rootView = AnyView(
            Text(text).font(.helvetica(size, bold: true)).foregroundStyle(TextSharpProbe.ink).fixedSize()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading))
        host.traitOverrides.displayScale = screen * boost
    }
}
#else
/// PROBE ONLY: on the Mac, the screen as it is.
struct SharpScreen<Content: View>: View {
    let on: Bool, boost: CGFloat, env: EnvironmentValues
    @ViewBuilder let content: () -> Content
    var body: some View { content() }
}

/// PROBE ONLY: on the Mac, the plain Text.
struct HiResText: View {
    let text: String, size: CGFloat, boost: CGFloat
    var body: some View {
        Text(text).font(.helvetica(size, bold: true)).foregroundStyle(TextSharpProbe.ink).fixedSize()
    }
}
#endif
