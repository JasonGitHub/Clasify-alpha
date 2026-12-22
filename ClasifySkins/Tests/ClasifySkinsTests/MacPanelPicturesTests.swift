import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1167: real-size pictures of the Mac's song panel (188 high, a 44 bar, rows of 24) for
/// Designer 3: 3, 6, 7 and 20 songs, 1x and 2x, the last song selected (the reducer's place), and
/// one with the scroll bar shown (`SNAPSHOT_DIR/mac-panel/`).
extension PocketSnapshotTests {
    @Test(arguments: [3, 6, 7, 20]) func macSongPanelPictures(songs: Int) throws {
        for scrollBar in songs == 20 ? [false, true] : [false] {
            var s = sampleState()
            let album = Album(id: "spotify:album:c", name: "Album", artist: "Artist")
            s.library[0].tracks = (0..<songs).map { i in
                Track(id: "t\(i)", title: "Song \(i + 1)", artist: "Artist", duration: 200, album: album)
            }
            s.stack.append(Frame(screen: .coverFlow))
            s.stack.append(Frame(screen: .albumPanel(album: "spotify:album:c")))
            s.top.sel = songs - 1
            s.top.off = max(songs - panelRows, 0)
            if scrollBar { s.scrollUntil = 999 }
            for scale in [1, 2] {
                let skin = PocketSkin(state: s, interactive: false, pressed: nil).environment(\.animationTime, 1)
                let renderer = ImageRenderer(content: skin)
                renderer.scale = CGFloat(scale)
                let image = try #require(renderer.cgImage)
                #expect(image.height == Int(PocketSkin.size.height) * scale)
                guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { continue }
                let folder = URL(fileURLWithPath: dir).appendingPathComponent("mac-panel")
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                try png.write(to: folder.appendingPathComponent("panel-\(songs)\(scrollBar ? "-scrollbar" : "")-\(scale)x.png"))
            }
        }
    }
}
