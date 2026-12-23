import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23): the 4:3 screen on the 466 x 678
/// point display, at 3x for the masked MATCH pictures. The PNGs go to `SNAPSHOT_DIR` as
/// `duo-outer-<screen>.png`. The other phones' pictures (`phone-*`) do not change.
extension PocketSnapshotTests {
    static let duoOuter = Phone(name: "duo-outer", size: CGSize(width: 466, height: 678),
                                safe: EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84))

    /// `state` on the Duo's outer display: the app sent the short shape.
    func onDuoOuter(_ state: AppState) -> AppState {
        var s = state
        _ = reduce(&s, .screenShape(.short), Dependencies(now: { 100 }, random: { _ in 0 }))
        #expect(s.phoneScreen == .short && s.features.twoLineRows == 5)
        return s
    }

    @discardableResult
    func renderDuoOuter(_ state: AppState, _ name: String, artwork: Artwork) throws -> Snapshot {
        let phone = Self.duoOuter
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, artwork)
            .environment(\.animationTime, 1)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        #expect(image.width == 1398 && image.height == 2034)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("duo-outer-\(name).png"))
        }
        let shot = Snapshot(bitmap: bitmap)
        let look = PhoneLook.outer43(size: phone.size, safe: phone.safe)
        func dark(_ x: CGFloat, _ y: CGFloat) -> Bool {  // at 3x, not `Snapshot.scale`
            let c = bitmap.colorAt(x: Int(x * 3), y: Int(y * 3))?.usingColorSpace(.sRGB) ?? .clear
            return max(c.redComponent, c.greenComponent, c.blueComponent) * 255 < 120
        }
        // Black beside the ring (left, and right between the ring and the camera's place), lit
        // inside the screen's corner, black at the wheel's center and under the wheel.
        #expect(dark(30, look.screen.midY) && dark(420, look.screen.midY + 40), "\(name): body beside the screen")
        #expect(!dark(look.screen.minX + 4, look.screen.minY + 4), "\(name): title bar lit")
        #expect(dark(look.wheel.midX, look.wheel.midY) && dark(233, 670), "\(name): wheel center, below the wheel")
        return shot
    }

    @Test func theDuoOuterDisplayShowsThe43Screen() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        let s = onDuoOuter(phoneLibrary())
        func open(_ screens: [Screen], _ name: String, sel: Int = 1) throws {
            var next = s
            next.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
            next.top.sel = sel
            try renderDuoOuter(next, name, artwork: art)
        }
        try open([], "main-menu")
        try open([.playlists, .tracks(playlist: "spotify:playlist:a")], "songs", sel: 3)
        try open([.albums], "albums", sel: 2)
        try open([.now], "now-playing", sel: 0)
        try open([.coverFlow], "cover-flow", sel: 2)
        try open([.coverFlow, .albumPanel(album: "applemusic:album:2")], "cover-flow-panel", sel: 1)
        try open([.settings], "settings", sel: 2)
    }

    /// The same state with the tall shape draws the phone body as before: only a short shape
    /// moves the screen.
    @Test func aTallShapeKeepsThePhoneLayout() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        var s = phoneLibrary()
        _ = reduce(&s, .screenShape(.short), Dependencies(now: { 100 }, random: { _ in 0 }))
        _ = reduce(&s, .screenShape(.tall), Dependencies(now: { 100 }, random: { _ in 0 }))
        #expect(s.phoneScreen == .tall)
        let phone = Self.phones[2]  // Pro Max
        let back = try renderPhone(s, phone, "main-after-short", artwork: art)
        let never = try renderPhone(phoneLibrary(), phone, "main-never-short", artwork: art)
        #expect(back.bitmap.tiffRepresentation == never.bitmap.tiffRepresentation)
    }
}
