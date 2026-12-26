import AppKit
import ClasifyCore
import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// The lock card in Dark Mode (Designer 3's dark-mode-build-spec.md, "Lock Screen card"; Jason's
/// build OK 20:59 JST 12-26). Pictures at 3x for the MATCH, Dark next to White:
/// `lock-dark-<phone>-<on|off>-<dark|white>-<cover>-<playing|paused>.png`.
extension PocketSnapshotTests {
    /// The card's colors as numbers. White and Blue are the values from before Dark Mode.
    @Test func theLockCardsColorsAreTheSpecs() {
        struct Colors: Equatable { var top, bottom, title, artist, count, time, fill, track: UInt32 }
        let table: [(ScreenGlass, Bool, Colors)] = [
            (.white, false, Colors(top: 0xffffff, bottom: 0xf0f1f3, title: 0x000000, artist: 0x1e1e1e, count: 0x292929, time: 0x000000, fill: 0x6993c5, track: 0x787880)),
            (.blue, false, Colors(top: 0xf4f8fb, bottom: 0xd6e2ec, title: 0x000000, artist: 0x1e1e1e, count: 0x292929, time: 0x000000, fill: 0x6993c5, track: 0x787880)),
            (.dark, false, Colors(top: 0x22262b, bottom: 0x121417, title: 0xffffff, artist: 0xe4e7ea, count: 0xc9ced4, time: 0xf2f4f6, fill: 0x7fb2ea, track: 0x969ca8)),
            (.white, true, Colors(top: 0x505050, bottom: 0x474849, title: 0x191919, artist: 0x191919, count: 0x1a1a1a, time: 0x191919, fill: 0x1c2232, track: 0x3b3b3c)),
            (.blue, true, Colors(top: 0x494c4d, bottom: 0x3a4045, title: 0x191919, artist: 0x191919, count: 0x1a1a1a, time: 0x191919, fill: 0x1c2232, track: 0x34373a)),
            (.dark, true, Colors(top: 0x0a0b0c, bottom: 0x060606, title: 0x8c8c8c, artist: 0x787878, count: 0x707070, time: 0x8c8c8c, fill: 0x4b6a8c, track: 0x303236)),
        ]
        func hex(_ color: Color) -> UInt32 {
            let c = srgb(color)
            return UInt32(c.r) << 16 | UInt32(c.g) << 8 | UInt32(c.b)
        }
        func alpha(_ color: Color) -> Double { Double(NSColor(color).usingColorSpace(.sRGB)?.alphaComponent ?? 0) }
        for (screen, off, colors) in table {
            let look = LockLook(off: off, screen: screen)
            let glass = off ? look.palette.cardOff.glass : look.palette.cardOn.glass
            let drawn = Colors(top: hex(glass.top), bottom: hex(glass.bottom), title: hex(look.title), artist: hex(look.artist),
                               count: hex(look.position), time: hex(look.time), fill: hex(look.barFill), track: hex(look.barTrack))
            #expect(drawn == colors, "\(screen.rawValue), \(off ? "Always-On" : "On")")
            let trackAlpha: Double = off ? 1 : screen == .dark ? 0.32 : 0.24
            #expect(abs(alpha(look.barTrack) - trackAlpha) < 0.005)
            // The body, the edge and the wheel are the same in every look.
            let device: [UInt32] = [look.body, look.edge, look.ringTop, look.ringBottom, look.keys].map(hex)
            let built: [UInt32] = off ? [0x101010, 0x161616, 0x242424, 0x1d1d1d, 0x5c5c5c] : [0x1c1c1c, 0x2a2a2a, 0x3c3c3c, 0x303030, 0x999999]
            #expect(device == built)
        }
    }

    /// Always-On, Dark: a black cover shows against the glass (Jason's OK 23:14 JST 12-26). `LockDim`
    /// makes black #191919; the first glass, #1b1c1d to #181818, hid it.
    @Test func aBlackCoverShowsOnTheDarkAlwaysOnGlass() {
        let glass = PocketPalette.dark.cardOff.glass
        let darkest = Int(LockDim.table[0])
        for color in [glass.top, glass.bottom] {
            let c = srgb(color)
            let step = darkest - max(c.r, c.g, c.b)
            #expect(step >= 12, "the darkest cover is \(step) levels above the glass")
        }
    }

    /// "Dark" goes through the card's saved state and stays under ActivityKit's 4 KB, and a new look
    /// alone is a reason to send. (A card with "Blue" or with no look: `aLockStateWithNoScreenDecodes`.)
    @Test func aDarkLockStateDecodesAndSends() throws {
        let busy = try #require(Self.busyCover())
        let cover = try #require(LockCardContent.thumbnail(of: busy))
        var white = lockContent(cover: cover)
        white.screen = .white
        var dark = white
        dark.screen = .dark
        let data = try JSONEncoder().encode(dark)
        #expect(data.count < 4096)
        #expect(try JSONDecoder().decode(LockCardContent.self, from: data).screen == .dark)
        #expect(LockCardContent.differs(white, dark, at: Self.lockAt))
        #expect(!LockCardContent.differs(dark, dark, at: Self.lockAt))
    }

    /// The card gets the look from the core (`cardLook`). On Auto a change of the iPhone's look in
    /// the background waits until the app is in front (Jason "Card changes a little later").
    @Test func theLockCardTakesTheLookFromTheCore() throws {
        var s = AppState(platform: .phone)
        s.setupDone = true
        s.stack = [Frame(screen: .main)]
        s.library = [Playlist(id: "p", name: "Mix", tracks: [Track(id: "t", title: "Song", artist: "Artist", duration: 200)])]
        s.current = TrackRef(playlist: "p", track: "t")
        let env = Dependencies(now: { 100 }, random: { _ in 0 })
        func look() -> ScreenGlass? { LockCardContent.now(in: s, at: Self.lockAt, cover: nil)?.screen }
        // The switch is off: the Color setting, as before.
        for color in [ScreenGlass.white, .blue] {
            s.screenGlass = color
            #expect(look() == color)
        }
        s.darkModeTest = true
        #expect(look() == .white)  // Auto, the iPhone in Light Mode
        _ = reduce(&s, .systemLook(dark: true), env)
        #expect(look() == .dark)
        _ = reduce(&s, .appInactive, env)
        _ = reduce(&s, .systemLook(dark: false), env)
        #expect(look() == .dark)  // in the background: the old look
        _ = reduce(&s, .appActive, env)
        _ = reduce(&s, .systemLook(dark: false), env)
        #expect(look() == .white)
        s.darkMode = .on
        #expect(look() == .dark)
        _ = reduce(&s, .systemLook(dark: true), env)
        s.darkMode = .off
        #expect(look() == .white)
    }

    @Test func theLockCardInDarkNextToWhite() throws {
        let light = try #require(Self.plainCover(0xf2e6c8, stripes: 0xffffff))
        let dim = try #require(Self.plainCover(0x1b2436, stripes: 0x34405a))
        let covers: [(String, CGImage?)] = [("light", light), ("dark", dim), ("none", nil)]
        let glass: [String: (top: Int, bottom: Int)] = [
            "on-white": (0xff, 0xf1), "on-dark": (0x26, 0x14), "off-white": (0x50, 0x48), "off-dark": (0x0b, 0x06),
        ]
        let scale = 3
        for (width, phone) in [(408, "pro-max"), (343, "se")] {
            for (off, screen) in [(false, ScreenGlass.white), (false, .dark), (true, .white), (true, .dark)] {
                let look = "\(off ? "off" : "on")-\(screen == .dark ? "dark" : "white")"
                for (coverName, cover) in covers {
                    for playing in [true, false] {
                        var content = lockContent(playing: playing)
                        content.screen = screen
                        let card = LockCard(content: content, sharpCover: cover, still: Self.lockAt)
                            .frame(width: CGFloat(width), height: LockCard.size.height)
                            .environment(\.isLuminanceReduced, off)
                        let renderer = ImageRenderer(content: card)
                        renderer.scale = CGFloat(scale)
                        let image = try #require(renderer.cgImage)
                        let name = "\(phone)-\(look)-\(coverName)-\(playing ? "playing" : "paused")"
                        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
                           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("lock-dark-\(name).png"))
                        }
                        // The glass over the title and under the time row (green).
                        let want = try #require(glass[look])
                        let top = try srgbPixel(image, 150 * scale, 15 * scale).g
                        let bottom = try srgbPixel(image, 150 * scale, 135 * scale).g
                        #expect(abs(top - want.top) <= 2 && abs(bottom - want.bottom) <= 2, "\(name): glass \(top), \(bottom)")
                    }
                }
            }
        }
    }
}
