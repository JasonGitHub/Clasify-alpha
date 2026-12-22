import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1167 (Jason's OK 02:59 JST 12-23, Designer 3's numbers): on the Duo's 4:3 outer screen
/// (225 high) "Music" has its middle at y 106 (same size), and the silk and the covers ride at
/// 0.74 of their heights; Hello's silk too. Only the short phone measures carry these numbers, so
/// the Mac (also 225 high) and the tall phones keep today's look.
extension FirstMusicSnapshotTests {
    @Test func onlyTheShortPhoneMovesTheWelcome() {
        #expect(PocketMeasures.phone43.welcomeSilk == 0.74 && PocketMeasures.phone43.welcomeWordY == 106)
        for m in [PocketMeasures(), PocketMeasures.phone] {
            #expect(m.welcomeSilk == 1 && m.welcomeWordY == 142)
        }
    }

    /// The pen line on the Duo's outer screen at "You're all set" (no covers): ink 36 points
    /// higher than on the tall phone (word middle 106, not 142).
    @Test func theWordSitsHigherOnTheDuoOuterScreen() throws {
        var s = allowed(ready: 113)
        _ = reduce(&s, .screenShape(.short), Dependencies(now: { 113 }, random: { _ in 0 }))
        #expect(s.phoneScreen == .short)
        let set = try #require(s.firstRun.allSetAt), doors = try #require(s.firstRun.exitAt)
        let phone = PocketSnapshotTests.duoOuter
        let look = PhoneLook.outer43(size: phone.size, safe: phone.safe)
        let none = Artwork { _ in nil }
        func shot(_ time: Double) throws -> NSBitmapImageRep {
            let skin = PocketSkin(state: s, interactive: false, phone: true)
                .environment(\.phoneSafeArea, phone.safe)
                .environment(\.animationTime, time)
                .environment(\.artwork, none)
                .frame(width: phone.size.width, height: phone.size.height)
            let renderer = ImageRenderer(content: skin)
            renderer.scale = 1
            return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        }
        let full = try shot(set), bare = try shot(doors + 1.25)
        let shape = FirstMusic.shape
        func ink(at share: Double, lift: CGFloat) -> Int {
            let a: CGPoint = shape.point(at: shape.mainLength * share)
            // Screen points times `look.scale`: the outer screen is drawn 1.09 times its size.
            let sx: CGFloat = FirstMusic.origin.x + a.x * FirstMusic.scale
            let sy: CGFloat = FirstMusic.origin.y + a.y * FirstMusic.scale - lift
            let x: CGFloat = look.screen.minX + sx * look.scale, y: CGFloat = look.screen.minY + sy * look.scale
            let c = rgb(full, x, y, 1), b = rgb(bare, x, y, 1)
            let dr: Int = abs(c.r - b.r), dg: Int = abs(c.g - b.g), db: Int = abs(c.b - b.b)
            return dr + dg + db
        }
        // 19 points along the pen line: count those with ink at the new place (36 points higher)
        // and at today's place. CI on the red commit read ink at only a few of the new places.
        let shares = (1...19).map { Double($0) / 20 }
        let moved = shares.map { ink(at: $0, lift: 36) }, today = shares.map { ink(at: $0, lift: 0) }
        print("Duo outer pen ink, at 106:", moved, "at 142:", today)
        let inkedMoved = moved.filter { $0 > 60 }.count, inkedToday = today.filter { $0 > 60 }.count
        #expect(inkedMoved >= 15 && inkedMoved > inkedToday + 5, "pen points inked at 106: \(inkedMoved), at 142: \(inkedToday)")
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = full.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("duo-outer-welcome-all-set-1x.png"))
        }
    }
}

/// #1167: the song panel on the Duo's outer screen has the Mac's sizes (188, a 44 bar, rows of
/// 24), so Core's 6 panel rows (`panelRows`) fill it: with 20 songs and the last one selected, the
/// selected row is whole and ends at the panel's bottom, 9 points over the screen's bottom.
/// Pictures `duo-outer-panel-<n>.png` (3x) for 3, 6, 7 and 20 songs.
extension PocketSnapshotTests {
    @Test(arguments: [3, 6, 7, 20]) func theDuoOuterSongPanelShowsWholeRows(songs: Int) throws {
        #expect(PocketMeasures.phone43.panelMax == 188 && PocketMeasures.phone43.panelBar == 44 && PocketMeasures.phone43.panelRow == 24)
        var s = onDuoOuter(phoneLibrary())
        let album = Album(id: "applemusic:album:p", name: "Album", artist: "Artist")
        let added = (0..<songs).map { i in
            Track(id: "p\(i)", title: "Song \(i + 1)", artist: "Artist", duration: 200, coverID: "c1", album: album)
        }
        // Apple Music's Cover Flow reads the library's songs (`albumsList`): add them there too.
        for k in s.library.indices where s.library[k].id == Playlist.libraryID || k == 0 { s.library[k].tracks += added }
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow), Frame(screen: .albumPanel(album: album.id))]
        s.top.sel = songs - 1
        s.top.off = max(songs - panelRows, 0)
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        try renderDuoOuter(s, "panel-\(songs)", artwork: Artwork { _ in cover })
        guard songs == 20 else { return }
        let phone = Self.duoOuter, look = PhoneLook.outer43(size: phone.size, safe: phone.safe)
        // The blue run down the panel's middle, read at 3x.
        let x = Int(look.screen.midX * 3)
        let rep = try renderedBitmap(s, phone)
        let blue = (Int(look.screen.minY * 3)..<Int(look.screen.maxY * 3)).filter { y in
            let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .clear
            return c.blueComponent * 255 > c.redComponent * 255 + 60 && c.blueComponent * 255 > 150
        }
        let first = try #require(blue.first), last = try #require(blue.last)
        let row = 24 * look.scale * 3, bottom = (look.screen.maxY - 9 * look.scale) * 3
        #expect(abs(CGFloat(last - first + 1) - row) <= 3, "one whole row: \(first)...\(last), row \(row)")
        #expect(abs(CGFloat(last + 1) - bottom) <= 3, "it ends at the panel's bottom: \(last), \(bottom)")
    }

    func renderedBitmap(_ state: AppState, _ phone: Phone) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.animationTime, 1)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 3
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }
}
