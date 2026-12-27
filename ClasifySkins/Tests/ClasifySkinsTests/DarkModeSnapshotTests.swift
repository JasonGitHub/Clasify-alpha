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
        var screens: [(String, AppState)] = [
            ("main", darkModePhone(sel: 1)),
            ("songs", darkModePhone([.playlists, .tracks(playlist: "spotify:playlist:a")], sel: 1)),
            ("settings-screen", darkModePhone([.settings, .settingsGroup(.screen)])),
            ("no-songs", empty),
            ("cant-reach", failed),
            ("about-report", report),
            ("access-off", accessOffPhone()),
            ("loading-covers", darkModePhone([.coverFlow]) { $0.top.loading = true }),
            ("toast", darkModePhone([.playlists]) { $0.toast = "Offline Mode On"; $0.toastUntil = .infinity }),
        ]
        // The battery in the title bar.
        let batteries: [(name: String, level: Double, power: Bool)] = [
            ("battery-60", 0.6, false), ("battery-low", 0.15, false), ("battery-charging", 0.6, true),
            ("battery-low-charging", 0.15, true), ("battery-full", 1, true),
        ]
        for b in batteries {
            let battery = Battery(level: b.level, charging: b.power && b.level < 1, onPower: b.power)
            screens.append((b.name, darkModePhone { $0.battery = battery }))
        }
        return screens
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

    /// The light sweep of Cover Flow's loading look runs to the bottom edge of the screen (Designer 3's
    /// MATCH, 23:35 JST 12-26: it stopped on a hard line at y 239 of 284.5, in White and in Dark). Down a
    /// strip at x 278...282, where the band is at this time, no 2 points differ from the next 2 by more
    /// than the band's own slope.
    @Test(arguments: ["se", "pro-max"]) func theLoadingSweepRunsToTheBottomEdge(name: String) throws {
        let phone = try #require(Self.phones.first { $0.name == name })
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let state = try #require(darkModeScreens.first { $0.0 == "loading-covers" }).1
        for system in [ColorScheme.light, .dark] {
            let grey = CoverEdgeTests.Grey(try #require(try darkModeShot(state, phone, system: system).cgImage))
            /// The mean grey from `y` to `y + 2`, in screen points.
            func mean(_ y: CGFloat) -> Double {
                let rows = Int(((look.screen.minY + y * look.scale) * 3).rounded())..<Int(((look.screen.minY + (y + 2) * look.scale) * 3).rounded())
                let columns = Int((look.screen.minX + 278 * look.scale) * 3)...Int((look.screen.minX + 282 * look.scale) * 3)
                var sum = 0.0
                for row in rows { for column in columns { sum += grey[column, row] } }
                return sum / Double(rows.count * columns.count)
            }
            let steps = stride(from: 210.0, through: 276.0, by: 0.5).map { (y: $0, step: abs(mean($0) - mean($0 + 2))) }
            let worst = try #require(steps.max { $0.step < $1.step })
            #expect(worst.step < 2.5, "\(name) \(system): a step of \(worst.step) at y \(worst.y + 2)")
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
