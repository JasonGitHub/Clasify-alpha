import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Jason 02:34-02:35 JST 12-18 ("Like Spotify"): the Mac's About row and its list's title are
/// "Third-Party Licenses"; the iPhone's About has no such row, and its legal text sits one row
/// higher. Real-size pictures (1x and 2x) to `SNAPSHOT_DIR` as `tpl-<name>-<scale>x.png`.
extension PocketSnapshotTests {
    /// `view` at `scale`, saved; read back at that scale.
    @discardableResult
    func renderTPL(_ view: some View, _ name: String, scale: Int) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(scale)
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("tpl-\(name)-\(scale)x.png"))
        }
        return bitmap
    }

    func macTPL(_ s: AppState) -> some View {
        PocketSkin(state: s, interactive: false).environment(\.animationTime, 10)
    }

    func phoneTPL(_ s: AppState, _ phone: Phone) -> some View {
        PocketSkin(state: s, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.animationTime, 10)
            .frame(width: phone.size.width, height: phone.size.height)
    }

    /// The Mac: the row reads "Third-Party Licenses" and fits on one line beside its arrow;
    /// the list's title says the same. The website app and the store app.

    /// The iPhone: About has the Version and Report a Problem rows, then the legal text, one row
    /// higher than on the Mac; its last step is 2, and nothing there is selected.
}
