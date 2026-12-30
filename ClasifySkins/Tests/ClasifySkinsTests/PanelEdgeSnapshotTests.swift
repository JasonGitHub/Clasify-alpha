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
/// light covers, dark covers, a short list and a long list scrolled to the middle
/// (`phone-<phone>-cla327-<glass>-<case>.png`, `pocket-cla327-<case>.png`,
/// and `...-1x.png`). Plus one frame of the turn (`cla327-turn-<phone|mac>.png`).
extension PocketSnapshotTests {
    /// The cases of the MATCH list: the covers' brightness, the songs and the scroll.
    struct PanelCase {
        let name: String, dark: Bool, songs: Int, scrolled: Bool
        /// CLA-329: the selected row and the first row on screen, when not the defaults.
        var sel: Int? = nil, off: Int? = nil
    }

    static let panelCases = [
        PanelCase(name: "light", dark: false, songs: 9, scrolled: false),
        PanelCase(name: "dark", dark: true, songs: 9, scrolled: false),
        PanelCase(name: "short", dark: false, songs: 3, scrolled: false),
        PanelCase(name: "long-middle", dark: false, songs: 24, scrolled: true),
        // CLA-329: the bar's shadow over the blue first row, and a row partly under the bar (the
        // list at its end).
        PanelCase(name: "first-selected", dark: false, songs: 9, scrolled: false, sel: 0),
        PanelCase(name: "end", dark: true, songs: 24, scrolled: true, sel: 23, off: 23),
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
        s.current = nil; s.isPlaying = false
        if phone { s.phoneLook = glass }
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


    /// One frame of the turn into the panel (0.75: the panel side, still turning), on the
    /// phone's and the Mac's measures, screen content only.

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
