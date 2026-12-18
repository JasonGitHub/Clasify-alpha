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

    /// Before 6 s (the 3 s picture): today's Now Playing. From 6 s (the 10 s picture): the same
    /// phone drawn by `ImageRenderer` at the screen's scale, which draws text as shapes after the
    /// `scaleEffect` (= text at its final pixels), shown as a picture. The grid fills the wheel's
    /// place in both.
    @State private var after: Image?
    @Environment(\.displayScale) private var displayScale

    public var body: some View {
        GeometryReader { outer in
            let safe = outer.safeAreaInsets
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    if let after {
                        after.resizable().frame(width: geo.size.width, height: geo.size.height)
                    } else {
                        PocketSkin(phoneState: Self.nowPlaying, send: { _ in })
                    }
                    grid(scale: geo.size.width * PhoneLook.screenShare / Pocket.screenWidth)
                        .frame(width: geo.size.width, height: geo.size.height * 0.56, alignment: .topLeading)
                        .background(Color.white)
                        .offset(y: geo.size.height * 0.44)
                }
                .task {
                    try? await Task.sleep(for: .seconds(6))
                    let phone = PocketSkin(phoneState: Self.nowPlaying, send: { _ in })
                        .environment(\.phoneSafeArea, safe)
                        .frame(width: geo.size.width, height: geo.size.height)
                    let renderer = ImageRenderer(content: phone)
                    renderer.scale = displayScale
                    if let cg = renderer.cgImage {
                        after = Image(decorative: cg, scale: displayScale)
                    }
                }
            }
            .ignoresSafeArea()
        }
    }

    /// Now Playing with a song and the Dolby Atmos mark, no cover.
    static var nowPlaying: AppState {
        var s = AppState(platform: .phone)
        s.signedIn = true
        s.service = .appleMusic
        s.words = .appleMusic
        let tracks = (1...773).map { Track(id: "t\($0)", title: "String Quartet in E-flat", artist: "Esmé Quartet", duration: 344) }
        s.library = [Playlist(id: Playlist.libraryID, name: "Songs", tracks: tracks)]
        s.loadedTracks = [Playlist.libraryID]
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t615")
        s.audioReport = AudioBadgeReport(.dolbyAtmos, track: "t615")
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
/// PROBE ONLY: on the Mac, the plain Text.
struct HiResText: View {
    let text: String, size: CGFloat, boost: CGFloat
    var body: some View {
        Text(text).font(.helvetica(size, bold: true)).foregroundStyle(TextSharpProbe.ink).fixedSize()
    }
}
#endif
