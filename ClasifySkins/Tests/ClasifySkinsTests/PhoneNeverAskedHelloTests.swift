import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1289 (Jason's build OK 16:27 JST 12-24, mock chip "12 · Never asked"): a set-up iPhone that
/// was never asked for Apple Music access. Before: the launch's failed restore showed the login
/// screen with Spotify's words (#1290's picture). Now: the built first-run Hello, and after the
/// center press and Allow, "Music". MATCH pictures `phone-pro-max-never-asked-launch.png` and
/// `phone-pro-max-never-asked-allowed.png`.
extension PocketSnapshotTests {

    /// The phone drawn as `renderPhone` draws it, saved, with no check of the title bar.
    func savePhone(_ state: AppState, _ phone: Phone, _ name: String, time: Double) throws {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, Artwork.none)
            .environment(\.animationTime, time)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(Snapshot.scale)
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-\(phone.name)-\(name).png"))
        }
    }
}
