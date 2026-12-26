import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The iPhone's White look (CLA-227; Dark Mode Off): the screens' background is #ffffff -> #f0f1f3,
/// not the Mac's Blue #f4f8fb -> #d6e2ec. Pictures at Pro Max size for
/// Designer 2's MATCH: `phone-pro-max-white-<screen>.png`. The main menu also comes with its
/// list pane kept Blue (`-pane-blue`), the open point for Jason.
extension PocketSnapshotTests {
    /// The background's color `units` above the screen's bottom, `x` units from its left edge.
    func glassColor(_ shot: Snapshot, _ phone: Phone, x: CGFloat, up units: CGFloat) -> (r: Int, g: Int, b: Int) {
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        return shot.rgb(Int(look.screen.minX + x * look.scale), Int(look.screen.maxY - units * look.scale))
    }

    func isWhiteGlass(_ c: (r: Int, g: Int, b: Int)) -> Bool { c.r > 232 && c.b - c.r < 8 }
    func isBlueGlass(_ c: (r: Int, g: Int, b: Int)) -> Bool { c.b - c.r > 14 }

    @Test func theBackgroundIsWhiteOnThePhone() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        var white = phoneLibrary()
        white.phoneLook = .white
        func open(_ screens: [Screen], _ name: String, sel: Int = 1, from s: AppState = white,
                  paneFollows: Bool = true) throws -> Snapshot {
            var next = s
            next.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
            next.top.sel = sel
            return try renderPhone(next, phone, name, artwork: art, paneFollowsScreenGlass: paneFollows)
        }
        // The main menu: the list pane follows the look; the other form keeps it Blue.
        let main = try open([], "white-main")
        #expect(isWhiteGlass(glassColor(main, phone, x: 20, up: 4)), "main: pane is White")
        let paneBlue = try open([], "white-main-pane-blue", paneFollows: false)
        #expect(isBlueGlass(glassColor(paneBlue, phone, x: 20, up: 4)), "main, pane Blue: pane is Blue")
        _ = try open([.playlists, .tracks(playlist: "spotify:playlist:a")], "white-songs", sel: 3)
        _ = try open([.now], "white-now", sel: 0)
        let flow = try open([.coverFlow], "white-cover-flow", sel: 2)
        #expect(isWhiteGlass(glassColor(flow, phone, x: 4, up: 4)), "Cover Flow's background is White")
        _ = try open([.coverFlow, .albumPanel(album: "applemusic:album:2")], "white-cover-flow-panel")
        // Settings, the Dark Mode row selected.
        let settingsWhite = try open([.settings, .settingsGroup(.screen)], "white-settings-screen", sel: 0)
        #expect(isWhiteGlass(glassColor(settingsWhite, phone, x: 150, up: 4)), "Settings in White")
        _ = try open([.settings, .about], "white-about", sel: 0)
    }
}
