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


    /// The light sweep of Cover Flow's loading look runs to the bottom edge of the screen (Designer 3's
    /// MATCH, 23:35 JST 12-26: it stopped on a hard line at y 239 of 284.5, in White and in Dark). Down a
    /// strip at x 278...282, where the band is at this time, no 2 points differ from the next 2 by more
    /// than the band's own slope.

    /// On is the same picture in both modes of the iPhone, also the toast's blur. Auto in Light Mode
    /// is Off, pixel for pixel.

    /// The Mac draws its Blue in both modes of the Mac.
}
