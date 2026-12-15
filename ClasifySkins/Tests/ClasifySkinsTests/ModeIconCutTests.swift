import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-330 (Jason 12:45 JST 12-15: "Can those just be transparent?"): the shuffle and repeat
/// icons' "cut", where one shape crosses another, shows the screen behind it. It was a stroke in
/// the Blue screen's color, so on the White screen it drew a grey outline.
extension PocketSnapshotTests {
    /// Pixels of an icon whose color is the old Blue cut color (#edf2f6). The icon is drawn on
    /// pure red: a clear cut shows red, and ink blended with red has green 188 or less, far from
    /// the cut's 242. (On white, anti-aliased edges of the light ink came within 2 of the cut
    /// color: run 49459908600 counted 1 or 2 such edge pixels with the fix in.)
    func cutPixels(_ kind: ModeIcon.Kind, ink: UInt32) throws -> Int {
        let view = ModeIcon(kind: kind).foregroundStyle(Color(hex: ink)).background(Color(hex: 0xff0000))
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(Snapshot.scale)
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let cut = try reference(0xedf2f6)
        var count = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let p = (r: Int(c.redComponent * 255), g: Int(c.greenComponent * 255), b: Int(c.blueComponent * 255))
                if abs(p.r - cut.r) <= 2 && abs(p.g - cut.g) <= 2 && abs(p.b - cut.b) <= 2 { count += 1 }
            }
        }
        return count
    }

    /// No pixel of the icons is the Blue screen's color: the cut is clear and shows the screen.
    @Test func theIconCutsShowTheScreenBehindThem() throws {
        for kind in [ModeIcon.Kind.shuffle, .repeatAll, .repeatOne] {
            for ink: UInt32 in [0x4f5965, 0xb4bcc5] {  // on and off (`PocketNowPlaying.iconColor`)
                let count = try cutPixels(kind, ink: ink)
                #expect(count == 0, "\(kind) ink \(String(ink, radix: 16)): \(count) pixels in the Blue cut color")
            }
        }
    }

    /// Real-size pictures for the look check (`SNAPSHOT_DIR`): Now Playing with shuffle off and
    /// on, repeat off, all and one, on the Pro Max in White and Blue, and on the Mac, at 1x and 2x.
    @Test func modeIconPicturesAtRealSize() throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let states: [(name: String, shuffle: Bool, repeatMode: RepeatMode)] = [
            ("shuffle-off-repeat-off", false, .off), ("shuffle-on-repeat-all", true, .all), ("shuffle-off-repeat-one", false, .one),
        ]
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        func save(_ view: some View, _ name: String, scale: Int) throws {
            let renderer = ImageRenderer(content: view)
            renderer.scale = CGFloat(scale)
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            let png = try #require(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("cla330-\(name)-\(scale)x.png"))
        }
        for state in states {
            for glass in [ScreenGlass.white, .blue] {
                var s = phoneLibrary()
                s.screenGlass = glass
                s.shuffle = state.shuffle
                s.repeatMode = state.repeatMode
                s.stack = [Frame(screen: .main), Frame(screen: .now)]
                let skin = PocketSkin(state: s, interactive: false, phone: true)
                    .environment(\.phoneSafeArea, phone.safe)
                    .environment(\.animationTime, 1)
                    .frame(width: phone.size.width, height: phone.size.height)
                for scale in [1, 2] { try save(skin, "phone-\(glass.rawValue.lowercased())-\(state.name)", scale: scale) }
            }
            var mac = sampleState()
            mac.current = TrackRef(playlist: Playlist.likedSongsID, track: "spotify:track:2")
            mac.isPlaying = true
            mac.t = 61
            mac.shuffle = state.shuffle
            mac.repeatMode = state.repeatMode
            mac.stack += [Frame(screen: .now)]
            let skin = PocketSkin(state: mac, interactive: false).environment(\.animationTime, 1)
            for scale in [1, 2] { try save(skin, "mac-\(state.name)", scale: scale) }
        }
    }
}
