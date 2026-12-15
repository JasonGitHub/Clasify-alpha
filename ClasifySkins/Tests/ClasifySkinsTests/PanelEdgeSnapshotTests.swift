import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-327 (Jason 12:03 JST 12-15): Cover Flow's song panel with no outline, a soft even
/// shadow, round corners (the last row cut by the round bottom), and the phone's side covers 6
/// closer. CLA-329 (Jason 12:40 JST 12-15): its top bar with a soft blend, softer text shadows,
/// no dark line, and a soft shadow on the list (cases first-selected and end). Real-size pictures for Designer 2's MATCH (spec song-panel-edge-build-spec.md):
/// the SE and the Pro Max (White and Blue screen) and the Mac, 2x and 1x, with the panel over
/// light covers, dark covers, a short list, a long list scrolled to the middle and the Now
/// Playing bar row (`phone-<phone>-cla327-<glass>-<case>.png`, `pocket-cla327-<case>.png`,
/// and `...-1x.png`). Plus one frame of the turn (`cla327-turn-<phone|mac>.png`).
extension PocketSnapshotTests {
    /// The cases of the MATCH list: the covers' brightness, the songs, the scroll and the bar.
    struct PanelCase {
        let name: String, dark: Bool, songs: Int, scrolled: Bool, bar: Bool
        /// CLA-329: the selected row and the first row on screen, when not the defaults.
        var sel: Int? = nil, off: Int? = nil
    }

    static let panelCases = [
        PanelCase(name: "light", dark: false, songs: 9, scrolled: false, bar: false),
        PanelCase(name: "dark", dark: true, songs: 9, scrolled: false, bar: false),
        PanelCase(name: "short", dark: false, songs: 3, scrolled: false, bar: false),
        PanelCase(name: "long-middle", dark: false, songs: 24, scrolled: true, bar: false),
        PanelCase(name: "bar", dark: false, songs: 24, scrolled: true, bar: true),
        // CLA-329: the bar's shadow over the blue first row, and a row partly under the bar (the
        // list at its end).
        PanelCase(name: "first-selected", dark: false, songs: 9, scrolled: false, bar: false, sel: 0),
        PanelCase(name: "end", dark: true, songs: 24, scrolled: true, bar: false, sel: 23, off: 23),
    ]

    static let lightCovers: [(CGFloat, CGFloat, CGFloat)] = [
        (0.95, 0.93, 0.88), (0.88, 0.92, 0.96), (0.97, 0.9, 0.8), (0.93, 0.95, 0.9), (0.9, 0.88, 0.95), (0.98, 0.96, 0.9), (0.86, 0.9, 0.88),
    ]
    static let darkCovers: [(CGFloat, CGFloat, CGFloat)] = [
        (0.08, 0.08, 0.1), (0.15, 0.05, 0.05), (0.05, 0.1, 0.18), (0.12, 0.12, 0.12), (0.1, 0.14, 0.06), (0.06, 0.06, 0.06), (0.18, 0.12, 0.2),
    ]

    /// Seven albums A to G; the panel is open on D, the middle one, with `songs` songs.
    func panelState(_ c: PanelCase, phone: Bool, glass: ScreenGlass = .white) -> (AppState, Artwork) {
        var s = phone ? phoneLibrary() : sampleState()
        let prefix = phone ? "applemusic:album:" : "spotify:album:"
        var tracks: [Track] = []
        for i in 0..<7 {
            let letter = String(UnicodeScalar(UInt8(65 + i)))
            let album = Album(id: prefix + "e\(i)", name: "Album \(letter)", artist: "Artist \(letter)")
            for k in 0..<(i == 3 ? c.songs : 1) {
                tracks.append(Track(id: "e\(i)-\(k)", title: "Song \(k + 1) of \(letter)", artist: "Artist \(letter)", duration: 200 + Double(k),
                                    coverID: "e\(i)", album: album))
            }
        }
        s.library[0].tracks = tracks
        if let i = s.library.firstIndex(where: { $0.id == Playlist.libraryID }) { s.library[i].tracks = tracks }
        s.coverFlowShows = .albumsOnly
        if c.bar {
            s.nowPlayingBar = true
            s.current = TrackRef(playlist: Playlist.likedSongsID, track: "e3-0")
            s.isPlaying = true; s.t = 61
        } else {
            s.current = nil; s.isPlaying = false
        }
        if phone { s.screenGlass = glass }
        s.refreshArt()
        var panel = Frame(screen: .albumPanel(album: prefix + "e3"))
        if c.scrolled { panel.sel = 12; panel.off = 9 } else { panel.sel = 1 }
        if let sel = c.sel { panel.sel = sel }
        if let off = c.off { panel.off = off }
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow), panel]
        s.stack[1].sel = 3
        let colors = c.dark ? Self.darkCovers : Self.lightCovers
        let images = colors.map { Self.solidImage(red: $0.0, green: $0.1, blue: $0.2) }
        let art = Artwork { id in
            guard id.hasPrefix("e"), let i = Int(id.dropFirst()), images.indices.contains(i) else { return nil }
            return images[i]
        }
        return (s, art)
    }

    @Test func theSongPanelHasRoundCornersASoftShadowAndCloserCovers() throws {
        #expect(PocketMeasures().flowSpread == 44 && abs(PocketMeasures.phone.flowSpread - 46.8) < 1e-9)
        #expect(AlbumPanel.radius == 5 && AlbumPanel.shadowOpacity == 0.34)
        for c in Self.panelCases {
            for phone in Self.phones where phone.name != "16" {
                for glass in [ScreenGlass.white, .blue] {
                    let (s, art) = panelState(c, phone: true, glass: glass)
                    #expect(AlbumPanel.Shown(s) != nil, "\(c.name): the panel shows")
                    let name = "cla327-\(glass == .white ? "white" : "blue")-\(c.name)"
                    try renderPhone(s, phone, name, artwork: art)
                    try savePhone1x(s, phone, name, artwork: art)
                }
            }
            let (s, art) = panelState(c, phone: false)
            let shot = try render(s, "cla327-\(c.name)", artwork: art)
            // The panel's top bar, 9 under the title bar.
            let bar = shot.rgb(Self.screenLeft + 150, Self.listTop + 9 + 30)
            #expect(bar.b > bar.r + 30 && bar.b < 200, "\(c.name) bar \(bar)")
            try savePanel(PocketSkin(state: s, interactive: false).environment(\.artwork, art), scale: 1, "pocket-cla327-\(c.name)-1x")
        }
    }

    /// One frame of the turn into the panel (0.75: the panel side, still turning), on the
    /// phone's and the Mac's measures, screen content only.
    @Test func theSongPanelMidTurn() throws {
        for (name, phone) in [("phone", true), ("mac", false)] {
            let (s, art) = panelState(Self.panelCases[0], phone: phone)
            let m = phone ? PocketMeasures.phone : PocketMeasures()
            let shown = try #require(AlbumPanel.Shown(s))
            let albums = s.coverFlowAlbums
            let frame = ZStack(alignment: .topLeading) {
                CoverFlowTurn(turn: 0.75, panel: shown, state: s) { spread in
                    CoverFlowStrip(albums: albums, covers: s.albumCovers, pos: 3, spread: spread, hidesMiddle: spread > 0)
                }
            }
            .frame(width: Pocket.screenWidth, height: m.screenHeight - 19, alignment: .topLeading)
            .background(Color.white)
            .clipped()
            .environment(\.artwork, art)
            .environment(\.pocketMeasures, m)
            try savePanel(frame, scale: 2, "cla327-turn-\(name)")
            try savePanel(frame, scale: 1, "cla327-turn-\(name)-1x")
        }
    }

    /// Saves `view` at `scale` pixels per point.
    private func savePanel(_ view: some View, scale: CGFloat, _ name: String) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
