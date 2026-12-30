import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-305 (Jason 14:19 JST 12-14, "12 together"): on the iPhone, Now Playing's cover and text
/// move 6 units down and its bottom row 6 units up. Real-size pictures (1x and 2x) of the SE and
/// the Pro Max for the MATCH: the time bar, the volume bar, the scrub bar, the shuffle slider
/// and the landing of the song panel's cover flight. The PNGs go to `SNAPSHOT_DIR` as
/// `phone-<phone>-cla305-<state>.png` (2x) and `...-1x.png`.
extension PocketSnapshotTests {
    /// Saves `state` on `phone` at 1x, the phone's real points.
    func savePhone1x(_ state: AppState, _ phone: Phone, _ name: String, artwork: Artwork = .none) throws {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, artwork)
            .environment(\.animationTime, 1)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width == Int(phone.size.width) && image.height == Int(phone.size.height))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-\(phone.name)-\(name)-1x.png"))
        }
    }

}
