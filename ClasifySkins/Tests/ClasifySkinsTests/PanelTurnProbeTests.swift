import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-327 (CTO on #885): the turn frame at 0.75 showed a seam. This draws the panel's turn at
/// 0.75 four ways, side by side, with a copy of `AlbumPanel`'s body: the edge of main 834140e
/// (top corners 3, the 25 % line, shadow 35 % radius 7 y 4) or CLA-327's (radius 5, shadow 34 %
/// radius 2), each with and without the whole-rows clip (`cla327-turn-probe-<phone|mac>.png`).
struct ProbePanel: View {
    let text: Labels.PanelText
    let height: CGFloat
    let newEdge: Bool, listClip: Bool

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                FadeLine(Text(text.album)).font(.helvetica(15, bold: true)).foregroundStyle(.white)
                FadeLine(Text(text.artist)).font(.helvetica(12, bold: true)).foregroundStyle(.white.opacity(0.88))
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .frame(height: AlbumPanel.barHeight - 1)
            .background(AlbumPanel.bar)
            Color(hex: 0x2d3642).frame(height: 1)
            Group {
                let rows = VStack(spacing: 0) {
                    ForEach(text.songs.indices, id: \.self) { i in
                        HStack(spacing: 12) {
                            FadeLine(Text(text.songs[i].title))
                            Spacer(minLength: 0)
                            Text(text.songs[i].length).monospacedDigit().fixedSize()
                        }
                        .font(.helvetica(13, bold: true))
                        .padding(.horizontal, 11)
                        .frame(height: AlbumPanel.rowHeight)
                        .foregroundStyle(i == 1 ? Color.white : Pocket.ink)
                        .background { if i == 1 { Pocket.selection } }
                        .overlay(alignment: .bottom) { Color.black.opacity(0.06).frame(height: 1) }
                    }
                }
                if listClip {
                    rows.frame(width: AlbumPanel.width, height: AlbumPanel.listHeight(height), alignment: .top).clipped()
                } else {
                    rows
                }
            }
            .frame(width: AlbumPanel.width, height: AlbumPanel.rowsHeight(height), alignment: .top)
            .clipped()
        }
        .frame(width: AlbumPanel.width, height: height)
        .background(Color(hex: 0xf4f6f8))
        .modifier(ProbeEdge(new: newEdge))
    }
}

struct ProbeEdge: ViewModifier {
    let new: Bool
    func body(content: Content) -> some View {
        if new {
            content.clipShape(RoundedRectangle(cornerRadius: 5)).shadow(color: .black.opacity(0.34), radius: 2)
        } else {
            content.clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3))
                .overlay {
                    UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                        .stroke(.black.opacity(0.25), lineWidth: 1).padding(-0.5)
                }
                .shadow(color: .black.opacity(0.35), radius: 7, y: 4)
        }
    }
}

extension PocketSnapshotTests {
    @Test func theSongPanelTurnProbe() throws {
        for (name, phone) in [("phone", true), ("mac", false)] {
            let (s, art) = panelState(Self.panelCases[0], phone: phone)
            let m = phone ? PocketMeasures.phone : PocketMeasures()
            let shown = try #require(AlbumPanel.Shown(s))
            let text = shown.text(in: s)
            let height = AlbumPanel.height(songs: text.songs.count, bar: false, m: m)
            let albums = s.coverFlowAlbums
            let frames = HStack(spacing: 8) {
                // main 834140e, CLA-327, CLA-327 with no list clip, main's edge with the list clip.
                let variants = [(false, false), (true, true), (true, false), (false, true)]
                ForEach(0..<4, id: \.self) { k in
                    let v = variants[k]
                    ZStack(alignment: .topLeading) {
                        CoverFlowStrip(albums: albums, covers: s.albumCovers, pos: 3, spread: 0.75, hidesMiddle: true)
                        ProbePanel(text: text, height: height, newEdge: v.0, listClip: v.1)
                            .scaleEffect(x: -1, y: 1)
                            .frame(width: AlbumPanel.width, height: height)
                            .modifier(CoverTurn(turn: 0.75, m: m))
                            .offset(x: AlbumPanel.left, y: AlbumPanel.top)
                    }
                    .frame(width: Pocket.screenWidth, height: m.screenHeight - 19, alignment: .topLeading)
                    .background(Color.white)
                    .clipped()
                }
            }
            .environment(\.artwork, art)
            .environment(\.pocketMeasures, m)
            let renderer = ImageRenderer(content: frames)
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
               let png = bitmap.representation(using: .png, properties: [:]) {
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("cla327-turn-probe-\(name).png"))
            }
        }
    }
}
