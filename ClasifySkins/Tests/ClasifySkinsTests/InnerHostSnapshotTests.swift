import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Plan part 10: the phone skin shows the album screen, full window, in place of the phone body
/// when `innerShows` (the Duo's inner display, an iPhone on its side). Pictures:
/// `phone-inner-<duo|side>.png` in `SNAPSHOT_DIR`.
@Suite @MainActor struct InnerHostSnapshotTests {
    let shots = InnerAlbumScreenSnapshotTests()

    func render(_ s: AppState, _ size: CGSize, _ name: String) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: s, interactive: false, phone: true)
            .environment(\.artwork, InnerAlbumScreenSnapshotTests.art)
            .frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(InnerAlbumScreenSnapshotTests.scale)
        let image = try #require(renderer.cgImage, "\(name): no picture")
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-inner-\(name).png"))
        }
        return bitmap
    }

    static func wide() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        _ = reduce(&s, .screenShape(.wide), Dependencies(now: { 100 }, random: { _ in 0 }))
        _ = reduce(&s, .flowTap(index: 4), Dependencies(now: { 100 }, random: { _ in 0 }))  // to the middle
        return s
    }

    // The sizes are main-actor statics, so the arguments carry the names only.
}
