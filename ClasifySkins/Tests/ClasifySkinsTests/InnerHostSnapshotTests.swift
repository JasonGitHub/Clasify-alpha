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
    @Test(arguments: ["duo", "side"])
    func thePhoneSkinDrawsTheAlbumScreenWhenItShows(name: String) throws {
        let size = name == "duo" ? InnerAlbumScreenSnapshotTests.duo : InnerAlbumScreenSnapshotTests.side
        let s = Self.wide()
        #expect(s.innerShows && s.innerIndex == 4)
        let m = InnerLayout(width: size.width, height: size.height).measures
        let shot = try render(s, size, name)
        // The middle cover where the album screen draws it, and no black phone body beside it.
        let middle = shots.rgb(shot, m.center, m.top + m.side / 2), want = try shots.flat("c4")
        #expect(shots.near(middle, want), "\(name): middle cover \(middle), want \(want)")
        let beside = shots.rgb(shot, 6, Double(size.height) / 2)
        #expect(max(beside.r, beside.g, beside.b) > 8, "\(name): black body beside the screen \(beside)")
        let title = shots.brightest(shot, top: m.top + m.side + m.titleGap, height: m.titleLine, center: m.center)
        #expect(title > 200, "\(name): no title (\(title))")
    }
}
