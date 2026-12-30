import AppKit
import ClasifyCore
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers

@testable import ClasifySkins

/// App Store pictures (Jason, 12-20): the iPhone app's own screens at the 6.9" size, 440 x 956
/// points at 3x = 1320 x 2868 pixels, RGB with no alpha, from the code on main. The covers are
/// made-up color squares (no real album art in the repository). The PNGs go to
/// `SNAPSHOT_DIR/store/store-<screen>.png`. The phone draws no iOS status bar: iOS draws its own;
/// the screen's title bar shows the battery, here full.
extension PocketSnapshotTests {
    static var storePhone: Phone { phones[2] }  // the Pro Max: 440 x 956
    static let storeScale = 3

    /// Made-up covers: a diagonal two-color blend per album, each album its own hues.
    static let storeCovers: [String: CGImage] = {
        let hues: [String: (Double, Double)] = ["c0": (0.02, 0.10), "c1": (0.58, 0.68), "c2": (0.12, 0.95),
                                                "c3": (0.78, 0.88), "c4": (0.45, 0.55), "pc": (0.62, 0.95)]
        var out: [String: CGImage] = [:]
        for (id, (a, b)) in hues {
            let side = 240
            let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            let colors = [NSColor(hue: a, saturation: 0.75, brightness: 0.9, alpha: 1).cgColor,
                          NSColor(hue: b, saturation: 0.8, brightness: 0.45, alpha: 1).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1])!
            c.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: side, y: side), options: [])
            c.setFillColor(gray: 1, alpha: 0.18)
            c.fillEllipse(in: CGRect(x: side / 4, y: side / 4, width: side / 2, height: side / 2))
            out[id] = c.makeImage()!
        }
        return out
    }()

    static let storeArt = Artwork { id in storeCovers[String(id.prefix(2))] ?? storeCovers["c0"] }

    /// Made-up names for the pictures: no real song, artist or album.
    static let storeArtists = ["The Lanterns", "Mira Vale", "Northbound", "June Harbor", "Echo Field"]
    static let storeAlbums = ["Golden Coast", "Neon Rivers", "Paper Moons", "Late Bloom", "Static Hearts"]
    static let storeTitles = ["Morning Light", "Slow Fade", "Wildflower", "Satellite", "Low Tide"]

    /// The phone's library with made-up names, a playlist to open, a full battery and a song playing.
    func storeLibrary() -> AppState {
        var s = phoneLibrary()
        let songs = ["Open Road", "Night Drive", "Coastline", "Slow Motion", "Blue Light", "Summer Rain",
                     "Northern Sky", "Afterglow", "City Lights", "Homeward"].enumerated().map { i, title in
            Track(id: "r\(i)", title: title, artist: "Artist \(i % 5)", duration: 200, coverID: "c\(i % 5)",
                  album: Album(id: "applemusic:album:\(i % 5)", name: "", artist: "Artist \(i % 5)"))
        }
        s.library.append(Playlist(id: "applemusic:playlist:road", name: "Road Trip", tracks: songs, coverID: "pc"))
        s.loadedTracks.insert("applemusic:playlist:road")
        func named(_ name: String) -> String {
            guard name.hasPrefix("Artist "), let i = Int(name.dropFirst(7)) else { return name }
            return Self.storeArtists[i % 5]
        }
        for p in s.library.indices {
            for t in s.library[p].tracks.indices {
                var track = s.library[p].tracks[t]
                track.artist = named(track.artist)
                if track.id.hasPrefix("t"), let i = Int(track.id.dropFirst()) { track.title = Self.storeTitles[i % 5] }
                if var album = track.album, let i = Int(album.id.split(separator: ":").last ?? "") {
                    album.name = Self.storeAlbums[i % 5]
                    album.artist = album.artist.map(named)
                    track.album = album
                }
                s.library[p].tracks[t] = track
            }
        }
        s.battery = Battery(level: 1, charging: false, onPower: false)
        s.refreshArt()
        return s
    }

    /// Draws `view` at 3x on black, as RGB with no alpha, and saves it as `store/store-<name>.png`.
    @discardableResult
    func storeShot(_ view: some View, size: CGSize, _ name: String) throws -> CGImage {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).background(Color.black))
        renderer.scale = CGFloat(Self.storeScale)
        return try storeSave(try #require(renderer.cgImage), name)
    }

    func storeSave(_ image: CGImage, _ name: String) throws -> CGImage {
        let (w, h) = (image.width, image.height)
        let context = try #require(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let flat = try #require(context.makeImage())
        #expect(flat.alphaInfo == .noneSkipLast, "\(name)")
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            let folder = URL(fileURLWithPath: dir).appendingPathComponent("store")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("store-\(name).png") as CFURL
            let file = try #require(CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(file, flat, nil)
            #expect(CGImageDestinationFinalize(file), "\(name)")
        }
        return flat
    }

    /// The whole phone at the store size.
    func storePhoneShot(_ state: AppState, _ name: String) throws {
        let phone = Self.storePhone
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, Self.storeArt)
            .environment(\.animationTime, 1)
        let image = try storeShot(skin, size: phone.size, name)
        #expect(image.width == 1320 && image.height == 2868, "\(name)")
    }

    @Test func appStoreScreensAtTheProMaxSize() throws {
        let s = storeLibrary()
        func open(_ screens: [Screen], sel: Int, _ change: (inout AppState) -> Void = { _ in }) -> AppState {
            var next = s
            next.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
            next.top.sel = sel
            change(&next)
            return next
        }
        // 1. Now Playing with a Lossless song, and with a Dolby Atmos song.
        try storePhoneShot(open([.now], sel: 0) { $0.audioReport = AudioBadgeReport(.lossless, track: "t2") }, "now-lossless")
        try storePhoneShot(open([.now], sel: 0) { $0.audioReport = AudioBadgeReport(.dolbyAtmos, track: "t2") }, "now-dolby-atmos")
        // 2. Cover Flow, a cover in the middle. 3. The main menu with its cover pane.
        try storePhoneShot(open([.coverFlow], sel: 2), "cover-flow")
        try storePhoneShot(open([], sel: 1), "main-menu")
        // 4. A playlist's songs, the fourth one selected.
        try storePhoneShot(open([.playlists, .tracks(playlist: "applemusic:playlist:road")], sel: 3), "playlist-songs")
        // 5. Settings > Wheel > Color, in three colors, as in the app before the bodies (CLA-408).
        for color in [WheelColor.black, .red, .cosmicOrange] {
            let wheel = open([.settings, .settingsGroup(.wheel)], sel: 0) { $0.wheelColor = color; $0.bodyBuildOff = true }
            var shot = wheel
            shot.top.sel = try #require(wheel.rows(for: wheel.top).firstIndex(of: .wheelColor))
            try storePhoneShot(shot, "wheel-\(Self.fileName(color))")
        }
        // The main menu in every wheel color, so the set matches.
        for color in WheelColor.allCases {
            try storePhoneShot(open([], sel: 1) { $0.wheelColor = color; $0.bodyBuildOff = true }, "main-menu-wheel-\(Self.fileName(color))")
        }
        // Now Playing in Offline Mode: the built airplane mark in the title bar.
        let offline = open([.now], sel: 0) { $0.offlineSetting = true }
        #expect(offline.isOffline)
        try storePhoneShot(offline, "now-offline")
        // 6. Now Playing with Screen On's dark look.
        try storePhoneShot(open([.now], sel: 0) { $0.keepScreenOn = true; $0.backlightDark = true }, "now-screen-on-dark")
    }

    /// 7. The first run: Hello at its end, and "Music" with the covers (the first-run tests' own
    /// made-up covers). 8. The lock screen card, which ClasifySkins draws (`LockCard`).
    @Test func appStoreFirstRunAndLockCard() throws {
        try AppState.$firstRunFadeOn.withValue(true) {
            let hello = FirstHelloSnapshotTests()
            let s = hello.hello()
            let end = try hello.render(s, at: 100 + FirstHello.opening + FirstHello.glowAt + 0.6, scale: Self.storeScale, "store-hello")
            _ = try storeSave(try #require(end.cgImage), "first-run-hello")
        }
        let music = FirstMusicSnapshotTests()
        let allowed = music.allowed(ready: 104)
        for (name, time) in [("first-run-music", 103 + FirstRunFlow.read), ("first-run-music-light", (allowed.firstRun.exitAt ?? 0) - 0.05)] {
            let shot = try music.render(allowed, at: time, scale: Self.storeScale, String?.none)
            _ = try storeSave(try #require(shot.cgImage), name)
        }
        let blend = try #require(Self.storeCovers["c2"])
        let cover = try #require(LockCardContent.thumbnail(of: blend))
        let content = LockCardContent(title: Self.storeTitles[2], artist: Self.storeArtists[2], album: Self.storeAlbums[2],
                                      position: 3, count: 12, playing: true, elapsed: 67, duration: 222, at: Self.lockAt, cover: cover)
        let card = LockCard(content: content, still: Self.lockAt)
        try storeShot(card, size: CGSize(width: 408, height: LockCard.size.height), "lock-card")
    }
}
