import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1157 STUDY ONLY (draft PR, not to merge): Designer 3's numbers for the 4:3 screen (300 x 225).
/// (1) The first run "Music" at 225: the word's middle at y 106, the silk and the covers at 0.74
/// of their heights (Hello's silk too). (2) The song panel at 4:3 on the Mac and the iPhone: 188
/// high, top bar 44, rows 24, the playing-song bar 24 with its line. The tall phone screen keeps
/// today's look. PNGs to `SNAPSHOT_DIR/duo-4x3/designer3/`.
extension PocketSnapshotTests {
    /// The song panel's 4:3 numbers, as the study gives them to a body.
    static func designer3Panel(_ m: PocketMeasures) -> PocketMeasures {
        var m = m
        (m.panelMin, m.panelMax, m.panelBar, m.panelRow, m.panelNowBar) = (188, 188, 44, 24, 24)
        return m
    }

    @discardableResult
    func designer3Shot(_ view: some View, size: CGSize, scale: CGFloat, _ name: String) throws -> Data {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        #expect(image.width == Int(size.width * scale), "\(name)")
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            let folder = URL(fileURLWithPath: dir).appendingPathComponent("duo-4x3/designer3")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try png.write(to: folder.appendingPathComponent("\(name).png"))
        }
        return png
    }

    /// The phone body on the Duo's outer display, with `measures` and the "Music" rule `fit`.
    func designer3Phone(_ state: AppState, measures: PocketMeasures, fit: FirstMusicFit = .today, artwork: Artwork,
                        time: Double, still: Bool = false) -> some View {
        PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneMeasures, measures)
            .environment(\.phoneSafeArea, Self.duoSafe)
            .environment(\.artwork, artwork)
            .environment(\.animationTime, time)
            .environment(\.firstMusicFit, fit)
            .environment(\.reduceMotionOverride, still)
            .background(Color.black)
    }

    /// (1) "Music" at 225 with Designer 3's numbers, and the tall screen, which must not change.
    @Test func designer3FirstRunMusic() throws {
        let music = FirstMusicSnapshotTests()
        let allowed = music.allowed(ready: 104)
        let allSet = try #require(allowed.firstRun.allSetAt)
        let exitAt = try #require(allowed.firstRun.exitAt)
        let start = 103.0  // Allow
        let moments: [(String, Double, Bool)] = [
            ("t5", start + 5, false), ("t5.5", start + 5.5, false), ("t6", start + 6, false),
            ("all-set", allSet + 0.4, false), ("light", exitAt - 0.05, false), ("still", start + FirstRunFlow.read, true),
            ("allow-after", start + 1.0 / 60, false),
        ]
        for (name, time, still) in moments {
            for scale: CGFloat in [1, 3] {
                let x = scale == 1 ? "-1x" : ""
                try designer3Shot(designer3Phone(allowed, measures: Self.duoFourThree, fit: .designer3, artwork: FirstMusicSnapshotTests.artwork,
                                                 time: time, still: still), size: Self.duoSize, scale: scale, "music-4x3-\(name)\(x)")
            }
            let tall = try designer3Shot(designer3Phone(allowed, measures: .phone, artwork: FirstMusicSnapshotTests.artwork, time: time, still: still),
                                         size: Self.duoSize, scale: 3, "music-tall-\(name)")
            let rule = try designer3Shot(designer3Phone(allowed, measures: .phone, fit: .designer3, artwork: FirstMusicSnapshotTests.artwork,
                                                        time: time, still: still), size: Self.duoSize, scale: 3, "check-tall-\(name)")
            #expect(rule == tall, "tall \(name): the rule changes the tall screen")
        }
        // Hello just before Allow (the press at 101, Allow at 103): its silk at 0.74 too.
        try AppState.$firstRunFadeOn.withValue(true) {
            var s = AppState(platform: .phone)
            s.service = .appleMusic
            let env = { (now: Double) in Dependencies(now: { now }, random: { _ in 0 }) }
            _ = reduce(&s, .libraryWords(.appleMusic), env(99))
            _ = reduce(&s, .launch, env(100))
            _ = reduce(&s, .restored(token: 1, ok: false), env(100))
            _ = reduce(&s, .select, env(101))
            for scale: CGFloat in [1, 3] {
                let x = scale == 1 ? "-1x" : ""
                try designer3Shot(designer3Phone(s, measures: Self.duoFourThree, fit: .designer3, artwork: FirstMusicSnapshotTests.artwork,
                                                 time: start - 1.0 / 60), size: Self.duoSize, scale: scale, "music-4x3-allow-before\(x)")
            }
            try designer3Shot(designer3Phone(s, measures: .phone, artwork: FirstMusicSnapshotTests.artwork, time: start - 1.0 / 60),
                              size: Self.duoSize, scale: 3, "music-tall-allow-before")
        }
    }

    /// (2) The song panel at 4:3: 3, 6, 7 and 20 songs (and 20 scrolled), with and without the
    /// playing-song bar, on the Mac body and the iPhone 4:3 body, 1x and 3x.
    @Test func designer3SongPanel() throws {
        let cases: [(String, Int, Int, Int)] = [("3", 3, 1, 0), ("6", 6, 1, 0), ("7", 7, 1, 0), ("20", 20, 1, 0), ("20-scrolled", 20, 12, 7)]
        for (name, songs, sel, off) in cases {
            for bar in [false, true] {
                // With the bar 5 rows show, so a scrolled list's first row is one further.
                let c = PanelCase(name: name, dark: false, songs: songs, scrolled: false, bar: bar, sel: sel,
                                  off: bar && off > 0 ? off + 1 : off)
                let label = "\(name)\(bar ? "-bar" : "")"
                let (mac, macArt) = panelState(c, phone: false)
                let macMeasures = Self.designer3Panel(PocketMeasures())
                #expect(AlbumPanel.height(songs: songs, bar: bar, m: macMeasures) == 188)
                let (phone, phoneArt) = panelState(c, phone: true)
                for scale: CGFloat in [1, 3] {
                    let x = scale == 1 ? "-1x" : ""
                    let macView = PocketSkin(state: mac, interactive: false)
                        .environment(\.phoneMeasures, macMeasures)
                        .environment(\.artwork, macArt)
                        .environment(\.animationTime, 1)
                    try designer3Shot(macView, size: PocketSkin.size, scale: scale, "panel-mac-\(label)\(x)")
                    try designer3Shot(designer3Phone(phone, measures: Self.designer3Panel(Self.duoFourThree), artwork: phoneArt, time: 1),
                                      size: Self.duoSize, scale: scale, "panel-phone43-\(label)\(x)")
                }
            }
        }
        // The rows' room holds whole rows: 6, or 5 over the bar.
        let m = Self.designer3Panel(PocketMeasures())
        #expect(AlbumPanel.rowsHeight(188, m: m) == 6 * 24 && AlbumPanel.rowsHeight(188, bar: true, m: m) == 5 * 24)
        #expect(AlbumPanel.scroll(off: 7, songs: 20, height: 188, m: m) == 7 * 24)
    }
}
