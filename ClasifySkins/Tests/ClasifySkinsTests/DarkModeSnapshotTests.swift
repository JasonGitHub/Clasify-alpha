import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The iPhone's Dark Mode (Designer 3's dark-mode-build-spec.md): lists, title bar, marks, messages
/// and toast. Pictures for the MATCH at 3x, White on the left and Dark on the right:
/// `dark-mode-<phone>-<screen>.png`.
extension PocketSnapshotTests {
    /// The whole phone at 3x, with the iPhone in Light or Dark Mode.
    func darkModeShot(_ state: AppState, _ phone: Phone, system: ColorScheme) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.colorScheme, system)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.animationTime, 1)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 3
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    func bytes(_ bitmap: NSBitmapImageRep) throws -> [UInt8] {
        Array(UnsafeBufferPointer(start: try #require(bitmap.bitmapData), count: bitmap.bytesPerRow * bitmap.pixelsHigh))
    }

    /// `white` and `dark` side by side.
    func saveDarkMode(_ white: NSBitmapImageRep, _ dark: NSBitmapImageRep, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let (l, r) = (try #require(white.cgImage), try #require(dark.cgImage))
        let both = HStack(spacing: 12) { Image(decorative: l, scale: 3); Image(decorative: r, scale: 3) }.background(Color.gray)
        let renderer = ImageRenderer(content: both)
        renderer.scale = 3
        let png = NSBitmapImageRep(cgImage: try #require(renderer.cgImage)).representation(using: .png, properties: [:])
        try png?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("dark-mode-\(name).png"))
    }

    /// The phone's library after setup, on Auto.
    func darkModePhone(_ screens: [Screen] = [], sel: Int = 0, _ change: (inout AppState) -> Void = { _ in }) -> AppState {
        var s = phoneLibrary()
        s.setupDone = true
        s.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
        s.top.sel = sel
        change(&s)
        return s
    }

    var darkModeScreens: [(String, AppState)] {
        var empty = emptyPhone([.main, .tracks(playlist: Playlist.songsID)])
        var failed = emptyPhone([.main, .tracks(playlist: Playlist.songsID)], error: true)
        empty.setupDone = true; failed.setupDone = true
        var report = aboutState(off: AppState.aboutStatusStep)  // Report a Problem, selected
        report.setupDone = true; report.darkMode = .auto
        return [
            ("main", darkModePhone(sel: 1)),
            ("songs", darkModePhone([.playlists, .tracks(playlist: "spotify:playlist:a")], sel: 1)),
            ("settings-screen", darkModePhone([.settings, .settingsGroup(.screen)])),
            ("no-songs", empty),
            ("cant-reach", failed),
            ("about-report", report),
            ("access-off", darkModePhone { $0.signedIn = false; $0.stack = [Frame(screen: .accessOff)] }),
            ("loading-covers", darkModePhone([.coverFlow]) { $0.top.loading = true }),
            ("toast", darkModePhone([.playlists]) { $0.toast = "Offline Mode On"; $0.toastUntil = .infinity }),
        ]
    }

    @Test func darkModeDrawsTheListsMessagesAndToast() throws {
        for name in ["se", "pro-max"] {
            let phone = try #require(Self.phones.first { $0.name == name })
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
            for (screen, state) in darkModeScreens {
                let white = try darkModeShot(state, phone, system: .light), dark = try darkModeShot(state, phone, system: .dark)
                try saveDarkMode(white, dark, "\(name)-\(screen)")
                // The glass, 4 units above the screen's bottom at its left edge, and the title bar's top.
                func lightness(_ shot: NSBitmapImageRep, _ y: CGFloat) -> CGFloat {
                    let x = Int((look.screen.minX + 3 * look.scale) * 3)
                    return shot.colorAt(x: x, y: Int(y * 3))?.usingColorSpace(.sRGB)?.brightnessComponent ?? -1
                }
                for y in [look.screen.minY + 4 * look.scale, look.screen.maxY - 4 * look.scale] {
                    #expect(lightness(white, y) > 0.85, "\(name) \(screen) white at \(y)")
                    #expect((0...0.4).contains(lightness(dark, y)), "\(name) \(screen) dark at \(y)")
                }
            }
        }
    }

    /// "Access is off" follows Dark Mode after the setup: its headline and its line are light on
    /// the dark glass, and dark on White.
    @Test func accessIsOffReadsInTheDark() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let state = try #require(darkModeScreens.first { $0.0 == "access-off" }).1
        /// The darkest and the lightest pixel of the band `y` (screen units), over the words.
        func range(_ system: ColorScheme, _ y: ClosedRange<CGFloat>) throws -> (CGFloat, CGFloat) {
            let shot = try darkModeShot(state, phone, system: system)
            var low: CGFloat = 1, high: CGFloat = 0
            for row in Int((look.screen.minY + y.lowerBound * look.scale) * 3)...Int((look.screen.minY + y.upperBound * look.scale) * 3) {
                for x in Int((look.screen.minX + 9 * look.scale) * 3)...Int((look.screen.minX + 100 * look.scale) * 3) {
                    let b = shot.colorAt(x: x, y: row)?.usingColorSpace(.sRGB)?.brightnessComponent ?? -1
                    (low, high) = (min(low, b), max(high, b))
                }
            }
            return (low, high)
        }
        // The headline (14 pt from 9 under the title bar), then the line (11 pt).
        for (y, light, dark) in [(30.0...42.0, 0.9, 0.25), (50.0...60.0, 0.65, 0.55)] as [(ClosedRange<CGFloat>, CGFloat, CGFloat)] {
            #expect(try range(.dark, y).1 > light, "Dark at \(y): the words are not light")
            #expect(try range(.light, y).0 < dark, "White at \(y): the words are not dark")
        }
    }

    /// On is the same picture in both modes of the iPhone, also the toast's blur. Auto in Light Mode
    /// is Off, pixel for pixel. An old Color value (Blue) changes no pixel in any look.
    @Test func onIsAlwaysDarkAndAnOldBlueShowsNowhere() throws {
        let phone = try #require(Self.phones.first { $0.name == "se" })
        for screens in [[], [.playlists, .tracks(playlist: "spotify:playlist:a")], [.now], [.coverFlow],
                        [.coverFlow, .albumPanel(album: "applemusic:album:2")], [.settings, .about]] as [[Screen]] {
            func shot(_ mode: DarkMode, _ system: ColorScheme, oldColor: ScreenGlass = .white) throws -> [UInt8] {
                try bytes(darkModeShot(darkModePhone(screens) {
                    $0.darkMode = mode
                    $0.screenGlass = oldColor
                    $0.toast = "Offline Mode On"; $0.toastUntil = .infinity
                }, phone, system: system))
            }
            let dark = try shot(.auto, .dark), onInLight = try shot(.on, .light), onInDark = try shot(.on, .dark)
            #expect(PixelDiff.worst(dark, onInLight) == 0, "On, iPhone in Light Mode")
            #expect(PixelDiff.worst(dark, onInDark) == 0, "On, iPhone in Dark Mode")
            let autoInLight = try shot(.auto, .light), offInLight = try shot(.off, .light), offInDark = try shot(.off, .dark)
            #expect(PixelDiff.worst(autoInLight, offInLight) == 0, "Auto, iPhone in Light Mode")
            #expect(PixelDiff.worst(dark, offInDark) > 100, "Dark is not White")
            for (mode, system, want) in [(DarkMode.auto, ColorScheme.light, autoInLight), (.auto, .dark, dark), (.off, .dark, offInDark)] {
                let old = try shot(mode, system, oldColor: .blue)
                #expect(PixelDiff.worst(old, want) == 0, "an old Blue shows: \(screens.last.map { "\($0)" } ?? "main"), \(mode), \(system)")
            }
        }
    }

    /// The Mac draws its Blue in both modes of the Mac.
    @Test func theMacsLookDoesNotFollowDarkMode() throws {
        var s = sampleState()
        s.darkMode = .on
        func shot(_ system: ColorScheme) throws -> [UInt8] {
            let skin = PocketSkin(state: s, interactive: false).environment(\.colorScheme, system).environment(\.animationTime, 1)
            let image = try #require(ImageRenderer(content: skin).cgImage)
            return try bytes(NSBitmapImageRep(cgImage: image))
        }
        let light = try shot(.light), dark = try shot(.dark)
        #expect(PixelDiff.worst(light, dark) == 0)
    }
}
