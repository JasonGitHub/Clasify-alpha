import ClasifyCore
import SwiftUI

/// PROBE ONLY (branch claude/text-sharpness-probe, never for main). The iPhone app shows this
/// over the player, so the simulator job's screenshots (3 s and 10 s after the launch, 3x) show:
/// before 6 s, the real Now Playing (Dolby Atmos mark) as `PhoneBody` draws it; from 6 s, a grid
/// on white: each item drawn at its final size and the same item drawn at unit size under
/// `scaleEffect(look.scale)`, as `PhoneBody` does. Jason 12:57 JST 12-18: the mark looks sharper
/// than the text.
public struct TextSharpProbe: View {
    let start = Date()
    public init() {}

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            if context.date.timeIntervalSince(start) < 6 {
                PocketSkin(phoneState: Self.nowPlaying, send: { _ in })
            } else {
                GeometryReader { geo in
                    grid(scale: geo.size.width * PhoneLook.screenShare / Pocket.screenWidth)
                }
                .ignoresSafeArea()
            }
        }
        .background(Color.white)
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
        .frame(height: 48, alignment: .topLeading)
    }

    private func grid(scale k: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 80)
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
            Spacer()
        }
        .padding(.leading, 20)
    }
}
