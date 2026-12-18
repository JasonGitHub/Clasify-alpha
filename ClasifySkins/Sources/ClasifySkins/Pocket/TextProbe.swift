import ClasifyCore
import SwiftUI

/// PROBE ONLY (branch claude/text-sharp-probe, never for main). The iPhone app shows this over
/// the player, so the simulator job's screenshots (3 s and 10 s after the launch, 3x) show:
/// before 6 s, the real Now Playing as `PhoneBody` draws it (with the audio quality mark); from
/// 6 s, a grid of rows in phone points, each 44 points high from y = 60:
/// 0 title 13 bold at its final size (13 x 1.304), 1 the same under `scaleEffect(1.304)`,
/// 2 count line 11 at its final size, 3 the same under `scaleEffect`, 4 title 13 flattened at
/// unit size (`drawingGroup`) then `scaleEffect` (what "drawn small, then enlarged" looks like),
/// 5 bars (Path) at their final size, 6 the same bars under `scaleEffect`.
public struct TextProbe: View {
    let start = Date()
    public init() {}

    static let lcd: CGFloat = 1.304
    static let ink = Color(hex: 0x1e1e1e)
    static let words = "HIIIlll Hello Hg 12"

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            if context.date.timeIntervalSince(start) < 6 { real } else { grid }
        }
        .ignoresSafeArea()
    }

    private var real: some View {
        PocketSkin(phoneState: Self.state) { _ in }
            .background(Color.black)
    }

    static var state: AppState {
        var s = AppState(platform: .phone)
        s.signedIn = true
        s.service = .appleMusic
        s.words = .appleMusic
        let album = Album(id: "applemusic:album:9", name: "Hello Mix", artist: "Eno")
        let list = "applemusic:playlist:hello"
        s.library = [Playlist(id: list, name: "Hello Mix", tracks: (0..<12).map { i in
            Track(id: "h\(i)", title: i == 0 ? "Hello Hill" : "Hello \(i)", artist: "Eno", duration: 200, coverID: "c\(i)", album: album)
        })]
        s.loadedTracks = [list]
        s.playlistsLoaded = true
        s.current = TrackRef(playlist: list, track: "h0")
        s.isPlaying = false
        s.t = 79
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        s.audioQuality = true
        s.audioReport = AudioBadgeReport(.lossless, track: "h0")
        return s
    }

    private func text(_ size: CGFloat) -> some View {
        Text(Self.words).font(.helvetica(size, bold: true)).foregroundStyle(Self.ink).fixedSize()
    }

    private func bars(_ k: CGFloat) -> some View {
        Path { p in
            for i in 0..<6 {
                // 1.7 units wide, at a fractional unit place, like a mark's strokes.
                p.addRect(CGRect(x: (3.3 + CGFloat(i) * 6.1) * k, y: 0, width: 1.7 * k, height: 10 * k))
            }
        }
        .fill(Self.ink)
        .frame(width: 60 * k, height: 10 * k, alignment: .topLeading)
    }

    private func row<V: View>(_ i: Int, _ view: V) -> some View {
        view.frame(width: 400, height: 44, alignment: .topLeading).offset(x: 20, y: 60 + 44 * CGFloat(i))
    }

    private var grid: some View {
        let k = Self.lcd
        return ZStack(alignment: .topLeading) {
            Color.white
            row(0, text(13 * k))
            row(1, text(13).scaleEffect(k, anchor: .topLeading))
            row(2, text(11 * k))
            row(3, text(11).scaleEffect(k, anchor: .topLeading))
            row(4, text(13).drawingGroup().scaleEffect(k, anchor: .topLeading))
            row(5, bars(k))
            row(6, bars(1).scaleEffect(k, anchor: .topLeading))
        }
    }
}
