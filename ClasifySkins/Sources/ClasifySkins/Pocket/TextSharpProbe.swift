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

    /// Strips of the real Now Playing (title bar to badge), one above the other: (1) a song with
    /// the Lossless badge, (2) Hi-Res Lossless, (3) Dolby Atmos, then (4) the window from the song
    /// title to the badge of the Lossless song with the badge words as one shape (`WordPaths`),
    /// drawn as today in both pictures. Before 6 s (the 3 s picture): strips 1-3 as built (unit
    /// size under `scaleEffect`). From 6 s (the 10 s picture): `PhoneBody` hosts strips 1-3 in a
    /// `UIHostingController` whose display scale is the screen's x `look.scale` (`SharpScreen`).
    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let after = context.date.timeIntervalSince(start) >= 6
            GeometryReader { geo in
                let cut: CGFloat = 260
                ZStack(alignment: .topLeading) {
                    strip(Self.nowPlaying(.lossless, title: "Clair de Lune"), size: geo.size, top: 0, height: cut)
                        .environment(\.textSharpProbe, after)
                    strip(Self.nowPlaying(.hiResLossless, title: "Clair de Lune"), size: geo.size, top: 0, height: cut)
                        .environment(\.textSharpProbe, after)
                        .offset(y: cut)
                    strip(Self.nowPlaying(.dolbyAtmos, title: "So What"), size: geo.size, top: 0, height: cut)
                        .environment(\.textSharpProbe, after)
                        .offset(y: 2 * cut)
                    strip(Self.nowPlaying(.lossless, title: "Clair de Lune"), size: geo.size, top: 90, height: geo.size.height - 3 * cut)
                        .environment(\.badgeWordsAsPath, true)
                        .offset(y: 3 * cut)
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

    private func grid(scale k: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 8)
            // 1: the title bar's 13 bold
            row(CGSize(width: 140, height: 16), scale: k) { f in
                Text("Now Playing").font(.helvetica(13 * f, bold: true)).foregroundStyle(Self.ink).fixedSize()
            }
            // 2: the count line's 11.7 bold
            row(CGSize(width: 140, height: 14), scale: k) { f in
                Text("615 of 773").font(.helvetica(11.7 * f, bold: true)).foregroundStyle(Self.ink).fixedSize()
            }
            // 3: the mark's words, system semibold 9.52
            row(CGSize(width: 140, height: 12), scale: k) { f in
                Text("Lossless").font(.system(size: AudioBadgeLine.wordsSize * f, weight: .semibold)).foregroundStyle(Self.ink).fixedSize()
            }
            // 4: the Dolby Atmos mark (a Path), 9 high
            row(CGSize(width: 140, height: 10), scale: k) { f in
                MarkShape(DolbyAtmosMark.fillPath, viewBox: DolbyAtmosMark.viewBox).fill(Self.ink, style: FillStyle(eoFill: true))
                    .frame(width: 9 * f * DolbyAtmosMark.viewBox.width / DolbyAtmosMark.viewBox.height, height: 9 * f)
            }
            // 5: a plain rectangle (a Path), 40 x 8 at 0.5 unit
            row(CGSize(width: 140, height: 10), scale: k) { f in
                Rectangle().fill(Self.ink).frame(width: 40 * f, height: 8 * f).offset(x: 0.5 * f, y: 0.5 * f)
            }
            // 6: the title's 13 bold inside drawingGroup, then enlarged
            row(CGSize(width: 140, height: 16), scale: k) { f in
                Text("Now Playing").font(.helvetica(13 * f, bold: true)).foregroundStyle(Self.ink).fixedSize().drawingGroup()
            }
            // 7: the title, its unit size at displayScale x scale, then enlarged (no drawingGroup)
            row(CGSize(width: 140, height: 16), scale: k) { f in
                Text("Now Playing").font(.helvetica(13 * f, bold: true)).foregroundStyle(Self.ink).fixedSize()
                    .modifier(ScaleOnly(scale: f == 1 ? k : 1))
            }
            // 8: the title through SharpProbe (drawingGroup at displayScale x scale), then enlarged
            row(CGSize(width: 140, height: 16), scale: k) { f in
                Text("Now Playing").font(.helvetica(13 * f, bold: true)).foregroundStyle(Self.ink).fixedSize()
                    .modifier(SharpProbe(on: f == 1, scale: k))
            }
            // 9: the title in a UIKit host whose display scale is the screen's x scale, then enlarged
            row(CGSize(width: 140, height: 16), scale: k) { f in
                HiResText(text: "Now Playing", size: 13 * f, boost: f == 1 ? k : 1)
            }
            Spacer()
        }
        .padding(.leading, 20)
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
