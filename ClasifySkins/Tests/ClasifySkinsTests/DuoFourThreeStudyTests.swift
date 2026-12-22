import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1157 STUDY ONLY (draft PR, not to merge): the iPhone Duo's outer display (466 x 678 points,
/// safe area right 84 and bottom 34) with the phone body drawn on a 4:3 screen (300 x 225, the
/// Mac's measures, with the phone's 120 Hz and push), next to today's tall screen (284.5) at the
/// same size. PNGs to `SNAPSHOT_DIR/duo-4x3/<measures>-<screen>.png`, 3x.
extension PocketSnapshotTests {
    static let duoSize = CGSize(width: 466, height: 678)
    static let duoSafe = EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)
    /// The Mac's screen (`PocketMeasures()`) with the phone's timing only.
    static let duoFourThree = PocketMeasures(screenHeight: 225, scrollInterval: 1.0 / 120, effectInterval: 1.0 / 120, push: .phone)

    func duoShot(_ state: AppState, _ name: String, artwork: Artwork = PocketSnapshotTests.storeArt, time: Double = 1) throws {
        for (label, measures) in [("4x3", Self.duoFourThree), ("tall", PocketMeasures.phone)] {
            let skin = PocketSkin(state: state, interactive: false, phone: true)
                .environment(\.phoneMeasures, measures)
                .environment(\.phoneSafeArea, Self.duoSafe)
                .environment(\.artwork, artwork)
                .environment(\.animationTime, time)
                .frame(width: Self.duoSize.width, height: Self.duoSize.height)
                .background(Color.black)
            let renderer = ImageRenderer(content: skin)
            renderer.scale = 3
            let image = try #require(renderer.cgImage)
            #expect(image.width == 1398 && image.height == 2034, "\(name)")
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
               let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                let folder = URL(fileURLWithPath: dir).appendingPathComponent("duo-4x3")
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try png.write(to: folder.appendingPathComponent("\(label)-\(name).png"))
            }
        }
    }

    @Test func duoOuterScreenAtFourThree() throws {
        let s = storeLibrary()
        func open(_ screens: [Screen], sel: Int = 0, _ change: (inout AppState) -> Void = { _ in }) -> AppState {
            var next = s
            next.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
            next.top.sel = sel
            change(&next)
            return next
        }
        let road = "applemusic:playlist:road"
        // Screens with a Mac version.
        try duoShot(open([], sel: 1), "main-menu")
        try duoShot(open([.playlists], sel: 1), "playlists")
        try duoShot(open([.playlists, .tracks(playlist: road)], sel: 3), "playlist-songs")
        try duoShot(open([.albums], sel: 1), "albums")
        try duoShot(open([.artists], sel: 1), "artists")
        try duoShot(open([.coverFlow], sel: 2), "cover-flow")
        try duoShot(open([.coverFlow, .albumPanel(album: "applemusic:album:2")], sel: 0), "song-panel")
        try duoShot(open([.now]), "now-playing")
        try duoShot(open([.settings]), "settings")
        try duoShot(open([.settings, .about]), "about")
        // iPhone only.
        try duoShot(open([.now]) { $0.audioReport = AudioBadgeReport(.lossless, track: "t2") }, "now-audio-badge")
        try duoShot(open([.now]) { $0.audioReport = AudioBadgeReport(.dolbyAtmos, track: "t2") }, "now-dolby-atmos")
        for group in SettingsGroup.allCases { try duoShot(open([.settings, .settingsGroup(group)]), "settings-\(group.rawValue)") }
        try duoShot(open([.settings, .settingsGroup(.screen), .brightness]), "brightness")
        try duoShot(open([.now]) { $0.keepScreenOn = true; $0.backlightDark = true }, "now-screen-on-dark")
        try duoShot(open([], sel: 1) { $0.offlineSetting = true }, "main-menu-offline-mark")
        try duoShot(open([.now]) { $0.offlineSetting = true }, "now-offline-mark")
        try duoShot(open([], sel: 1) { $0.toast = "You’re offline right now"; $0.toastUntil = 999 }, "offline-toast")
        try duoShot(open([.now]) { $0.toast = "Added to Library"; $0.toastUntil = 999 }, "now-library-add-toast")
        try duoShot(open([.settings]) { $0.hint = .menu; $0.hintAt = -7; $0.hintTip = true }, "tour-hint-menu")
        try duoShot(open([.now]) { $0.hint = .menu; $0.hintAt = -7; $0.hintTip = true }, "now-tour-hint")
        for screen in [Screen.accessOff, .noSongs, .loginFailed] {
            var m = s
            m.stack = [Frame(screen: screen)]
            try duoShot(m, "message-\(screen)")
        }
        // First run: Hello at its end, "Music" with the covers, and the light before the exit.
        try AppState.$firstRunFadeOn.withValue(true) {
            let hello = FirstHelloSnapshotTests().hello()
            try duoShot(hello, "first-run-hello", time: 100 + FirstHello.opening + FirstHello.glowAt + 0.6)
        }
        let music = FirstMusicSnapshotTests()
        let allowed = music.allowed(ready: 104)
        try duoShot(allowed, "first-run-music", artwork: FirstMusicSnapshotTests.artwork, time: 103 + FirstRunFlow.read)
        try duoShot(allowed, "first-run-music-light", artwork: FirstMusicSnapshotTests.artwork, time: (allowed.firstRun.exitAt ?? 0) - 0.05)
    }

    /// The first run "Music" scene on the Duo body under one layout rule. `label` names the files
    /// (`A`, `B`, `tall`); PNGs to `SNAPSHOT_DIR/duo-4x3/first-run/<label>-<name>.png`, 3x.
    @discardableResult
    func duoMusicShot(_ state: AppState, _ name: String, label: String, measures: PocketMeasures, fit: FirstMusicFit,
                      time: Double, still: Bool = false) throws -> Data {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneMeasures, measures)
            .environment(\.phoneSafeArea, Self.duoSafe)
            .environment(\.artwork, FirstMusicSnapshotTests.artwork)
            .environment(\.animationTime, time)
            .environment(\.firstMusicFit, fit)
            .environment(\.reduceMotionOverride, still)
            .frame(width: Self.duoSize.width, height: Self.duoSize.height)
            .background(Color.black)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            let folder = URL(fileURLWithPath: dir).appendingPathComponent("duo-4x3/first-run")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try png.write(to: folder.appendingPathComponent("\(label)-\(name).png"))
        }
        return png
    }

    /// STUDY: "Music" at 4:3 under rule A (heights by share) and B (A + word and covers scaled),
    /// and the tall screen, which every rule must leave as it is today (pixel-equal).
    @Test func duoFirstRunMusicAtFourThree() throws {
        let music = FirstMusicSnapshotTests()
        let allowed = music.allowed(ready: 104)
        let allSet = try #require(allowed.firstRun.allSetAt)
        let exitAt = try #require(allowed.firstRun.exitAt)
        let moments: [(String, Double, Bool)] = [
            ("music", 103 + FirstRunFlow.read, false), ("all-set", allSet + 0.4, false),
            ("light", exitAt - 0.05, false), ("still", 103 + FirstRunFlow.read, true),
        ]
        for (name, time, still) in moments {
            try duoMusicShot(allowed, name, label: "A", measures: Self.duoFourThree, fit: .shares, time: time, still: still)
            try duoMusicShot(allowed, name, label: "B", measures: Self.duoFourThree, fit: .sharesScaled, time: time, still: still)
            try duoMusicShot(allowed, name, label: "today-4x3", measures: Self.duoFourThree, fit: .today, time: time, still: still)
            let tall = try duoMusicShot(allowed, name, label: "tall", measures: .phone, fit: .today, time: time, still: still)
            // The tall screen: both rules draw today's pixels.
            for fit in [FirstMusicFit.shares, .sharesScaled] {
                let other = try duoMusicShot(allowed, name, label: "tall-check", measures: .phone, fit: fit, time: time, still: still)
                #expect(other == tall, "tall \(name) \(fit) differs from today")
            }
        }
        #expect(FirstMusicLayout(screenHeight: PocketMeasures.phone.screenHeight, fit: .sharesScaled).isToday)
    }
}
