import ClasifyCore
import SwiftUI

/// PROBE ONLY (branch claude/text-sharpness-probe, never for main). The iPhone app shows this
/// over the player, so the simulator job's screenshots (3x) show the pictures for Designer 3's
/// MATCH of #1022 (Jason picked "A: Sharp text", 00:48 JST 12-19). "Before" strips set
/// `sharpTextOff`, so `SharpText` draws as main does today. One fixed layout, top to bottom:
/// the empty Now Playing lines before, after; the filled lines before, after (same place); the
/// main menu rows before, after; Cover Flow's loading names before, after; the time row of the
/// empty form and of the filled Now Playing (after).
public struct TextSharpProbe: View {
    public init() {}

    public var body: some View {
        GeometryReader { outer in
            let safe = outer.safeAreaInsets
            GeometryReader { geo in
                let m = PocketMeasures.phone
                let look = PhoneLook(size: geo.size, safe: safe, screenHeight: m.screenHeight)
                let gap: CGFloat = 4, at = { (unit: CGFloat) in look.screen.minY + unit * look.scale }
                let lines = at(72), now: CGFloat = 130, top = look.screen.minY - 2, rows: CGFloat = 90
                let names = at(m.flowTop + m.flowSide + 39), name: CGFloat = 50
                let timeRow = at(m.screenHeight - 13.6 - m.nowRowLift - 24), time: CGFloat = 28
                VStack(spacing: gap) {
                    Color.white.frame(height: 40)  // under the Dynamic Island
                    strip(Self.empty, safe: safe, size: geo.size, top: lines, height: now, before: true)
                    strip(Self.empty, safe: safe, size: geo.size, top: lines, height: now, before: false)
                    strip(Self.filled, safe: safe, size: geo.size, top: lines, height: now, before: true)
                    strip(Self.filled, safe: safe, size: geo.size, top: lines, height: now, before: false)
                    strip(Self.menu, safe: safe, size: geo.size, top: top, height: rows, before: true)
                    strip(Self.menu, safe: safe, size: geo.size, top: top, height: rows, before: false)
                    strip(Self.flowLoading, safe: safe, size: geo.size, top: names, height: name, before: true)
                    strip(Self.flowLoading, safe: safe, size: geo.size, top: names, height: name, before: false)
                    strip(Self.empty, safe: safe, size: geo.size, top: timeRow, height: time, before: false)
                    strip(Self.filled, safe: safe, size: geo.size, top: timeRow, height: time, before: false)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                .background(Color.white)
            }
            .ignoresSafeArea()
        }
    }

    /// The part of the whole phone showing `state` from `top`, `height` points high.
    private func strip(_ state: AppState, safe: EdgeInsets, size: CGSize, top: CGFloat, height: CGFloat, before: Bool) -> some View {
        PocketSkin(phoneState: state, send: { _ in })
            .environment(\.phoneSafeArea, safe)
            .environment(\.sharpTextOff, before)
            .frame(width: size.width, height: size.height)
            .offset(y: -top)
            .frame(width: size.width, height: height, alignment: .top)
            .clipped()
    }

    /// The library of the loading test (`helloState`): lines that start with flat-topped capitals.
    static var hello: AppState {
        var s = AppState(platform: .phone)
        s.signedIn = true
        s.service = .appleMusic
        s.words = .appleMusic
        let album = Album(id: "applemusic:album:9", name: "Hello Mix", artist: "Eno")
        let list = "applemusic:playlist:hello"
        let tracks = (0..<3).map { i in
            Track(id: "h\(i)", title: i == 0 ? "Hello" : "Hello \(i)", artist: "Eno", duration: 200, coverID: nil, album: album)
        }
        s.library = [Playlist(id: Playlist.libraryID, name: "Songs", tracks: tracks), Playlist(id: list, name: "Hello Mix", tracks: tracks)]
        s.loadedTracks = [Playlist.libraryID, list]
        s.current = TrackRef(playlist: list, track: "h0")
        s.audioReport = AudioBadgeReport(.lossless, track: "h0")
        s.isPlaying = true
        s.t = 79
        return s
    }

    static var filled: AppState {
        var s = hello
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        return s
    }

    static var empty: AppState {
        var s = hello
        s.stack = [Frame(screen: .main), Frame(screen: .nowLoading(list: "applemusic:playlist:hello"), loading: true)]
        s.current = nil
        s.isPlaying = false
        return s
    }

    /// Cover Flow while its list loads: the name shapes.
    static var flowLoading: AppState {
        var s = hello
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow, loading: true)]
        return s
    }

    /// The main menu, for the list rows.
    static var menu: AppState {
        var s = hello
        s.stack = [Frame(screen: .main)]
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
    /// PROBE ONLY: `SharpText` draws as main does today (the "before" strips).
    @Entry var sharpTextOff = false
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
