import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-226 (Jason 21:31 JST 12-14): Keep Screen On's dark state on the iPhone. The screen, and
/// only the screen, through the lock card's formula (`LockDim`). Real-size pictures (2x and 1x)
/// of the SE and the Pro Max for Designer 2's MATCH: `phone-<phone>-cla226-dark-<screen>-<white|blue>.png`.
extension PocketSnapshotTests {
    /// The phone's library with a long title, so Now Playing's title scrolls.
    func darkLibrary(_ glass: ScreenGlass) -> AppState {
        var s = phoneLibrary()
        s.phoneLook = glass
        s.library[0].tracks[1].title = "A Very Long Song Title That Does Not Fit On One Line"
        s.current = TrackRef(playlist: s.library[0].id, track: s.library[0].tracks[1].id)
        s.isPlaying = true
        s.t = 42
        return s
    }

    /// As `renderPhone`, with no check that the screen is lit: here it is dark. `time` nil: no
    /// fixed time, the path the phone takes (the main menu's covers are platform views there).
    func renderDark(_ state: AppState, _ phone: Phone, _ name: String, artwork: Artwork, time: Double? = 1,
                    scale: Int = Snapshot.scale) throws -> Snapshot {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, artwork)
            .environment(\.animationTime, time)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(scale)
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-\(phone.name)-\(name)\(scale == 1 ? "-1x" : "").png"))
        }
        return Snapshot(bitmap: bitmap)
    }

    /// Codex on #857: on the phone the main menu's covers are platform views (`PanningCover`),
    /// which `ImageRenderer` cannot draw. With no fixed time (the phone's path), the dark copy
    /// still shows the covers, through the formula: the cover's red (217, 89, 51) is (59, 27, 26).

    /// A cover of red and blue stripes, 8 pixels wide, so a pan of a few points changes pixels.
    static func stripedImage() -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        for x in stride(from: 0, to: 64, by: 8) {
            context?.setFillColor(x % 16 == 0 ? CGColor(srgbRed: 0.85, green: 0.35, blue: 0.2, alpha: 1)
                                              : CGColor(srgbRed: 0.2, green: 0.35, blue: 0.85, alpha: 1))
            context?.fill(CGRect(x: x, y: 0, width: 8, height: 64))
        }
        return context?.makeImage()
    }

    /// The main menu panel's dark copy, drawn now, held at `held` or moving with the clock (nil).
    func darkPanel(_ tracks: [ClasifyCore.Track], art: Artwork, held: Double?, scale: CGFloat, name: String?) throws -> [UInt8] {
        var environment = EnvironmentValues()
        environment.artwork = art
        environment.pocketMeasures = .phone
        let size = CGSize(width: 150, height: 225)
        let image = try #require(DarkScreen<MainArt>.dimmed(MainArt(tracks: tracks), environment, size: size, scale: scale, held: held))
        if let name, let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-\(name)\(scale == 1 ? "-1x" : "").png"))
        }
        return try #require(K3DRimTests.rgba(image, Int(size.width * scale), Int(size.height * scale)))
    }

    /// CLA-226 (Jason 01:23 JST 12-15: "should split view panning also stop when dark? i see it
    /// jumping at 1hz"): while dark, the main menu's cover holds still. Two dark copies drawn one
    /// second apart are the same, pixel for pixel; without the hold the cover has moved.
    /// Pictures: `phone-cla226-dark-cover-held-0s` and `-1s`, at 2x and 1x.
    /// It waits with `Thread.sleep`, not `Task.sleep`: an await would let other tests on the main
    /// actor draw a live main menu, which sets `MainArt.liveStart` in the middle of this test.

    /// The screens Jason asked about: Now Playing, a menu, a list, Cover Flow and its song panel.
    func darkScreens(_ s: AppState) -> [(String, [Screen], Int)] {
        [("now", [.now], 0), ("main", [], 1), ("list", [.playlists, .tracks(playlist: s.library[0].id)], 1),
         ("cover-flow", [.coverFlow], 2), ("cover-flow-panel", [.coverFlow, .albumPanel(album: "applemusic:album:1")], 0)]
    }

    /// Each screen drawn dark is the lit screen through the formula, pixel by pixel: the copy
    /// that `ImageRenderer` draws for the dark look is the same picture as the screen in the
    /// phone. The body and the wheel do not change.

    /// The dark copy's cost at the Pro Max's real scale (3x): drawing the screen again and the
    /// formula's pass. It runs once a second while dark, never on a touch.

    /// #1267 way B (Builder 4's read of #1329): the inner album screen drawn turned has a global
    /// box with its sides swapped; its dark copy keeps the display's 3 pixels a point.
}
