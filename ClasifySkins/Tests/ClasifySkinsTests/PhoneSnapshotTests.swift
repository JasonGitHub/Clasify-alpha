import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-202 step 6: the iPhone body with its screens, drawn at three phone sizes, for Designer
/// 2's MATCH. The PNGs go to `SNAPSHOT_DIR` as `phone-<phone>-<screen>.png`. They replace the
/// survey of the plain LCD (`phone-size-*`).
extension PocketSnapshotTests {
    /// A phone: its points and its safe area (portrait).
    struct Phone {
        let name: String, size: CGSize, safe: EdgeInsets
    }

    static let phones = [
        Phone(name: "se", size: CGSize(width: 375, height: 667), safe: EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0)),
        Phone(name: "16", size: CGSize(width: 393, height: 852), safe: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)),
        Phone(name: "pro-max", size: CGSize(width: 440, height: 956), safe: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)),
    ]

    /// The whole phone: the black body, the screen and the wheel, at `phone`'s size.
    @discardableResult
    func renderPhone(_ state: AppState, _ phone: Phone, _ name: String, artwork: Artwork = .none, time: Double = 1) throws -> Snapshot {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, artwork)
            .environment(\.animationTime, time)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(Snapshot.scale)
        let image = try #require(renderer.cgImage)
        #expect(image.width == Int(phone.size.width) * Snapshot.scale)
        #expect(image.height == Int(phone.size.height) * Snapshot.scale)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-\(phone.name)-\(name).png"))
        }
        let shot = Snapshot(bitmap: bitmap)
        // The body is black beside the screen and at the wheel's center; the screen is lit.
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        #expect(shot.isDark(2, Int(look.screen.midY)), "\(phone.name) \(name): body beside the screen")
        #expect(shot.isDark(Int(look.wheel.midX), Int(look.wheel.midY)), "\(phone.name) \(name): wheel center")
        #expect(!shot.isDark(Int(look.screen.minX) + 4, Int(look.screen.minY) + 4), "\(phone.name) \(name): title bar")
        return shot
    }

    /// The phone's library: Apple Music, with albums so Cover Flow and Albums have covers.
    func phoneLibrary() -> AppState {
        var s = sampleState(platform: .phone)
        s.service = .appleMusic; s.words = .appleMusic
        let albums = ["Aja", "Blue", "Clouds", "Dark Side", "Eno"]
        s.library[0].tracks = albums.enumerated().map { i, name in
            Track(id: "t\(i)", title: "Song \(i + 1)", artist: "Artist \(i)", duration: 200, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: name, artist: "Artist \(i)"))
        }
        s.library[0].tracks += (0..<8).map { i in
            Track(id: "u\(i)", title: "Track \(i + 1)", artist: "Artist 2", duration: 200, coverID: "c2",
                  album: Album(id: "applemusic:album:2", name: "Clouds", artist: "Artist 2"))
        }
        // Apple Music's Albums and Cover Flow read the library's songs (`albumsList`), not liked songs.
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: s.library[0].tracks))
        s.loadedTracks = [Playlist.likedSongsID, Playlist.libraryID, "spotify:playlist:a"]
        s.playlistsLoaded = true
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t2")
        s.isPlaying = true
        s.t = 61
        s.artRow = .nowPlaying
        s.refreshArt()
        return s
    }

    @Test func thePhoneBodyWithItsMainScreensAtThreeSizes() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        let s = phoneLibrary()
        for phone in Self.phones {
            @discardableResult
            func open(_ screens: [Screen], _ name: String, sel: Int = 1) throws -> Snapshot {
                var next = s
                next.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
                next.top.sel = sel
                return try renderPhone(next, phone, name, artwork: art)
            }
            try open([], "main")
            try open([.now], "now", sel: 0)
            var shuffle = s
            shuffle.stack = [Frame(screen: .main), Frame(screen: .now)]
            shuffle.nowMode = .shuffle
            shuffle.shuffle = true
            try renderPhone(shuffle, phone, "now-shuffle", artwork: art)
            try open([.coverFlow], "cover-flow", sel: 2)
            try open([.coverFlow, .albumPanel(album: "applemusic:album:2")], "cover-flow-panel", sel: 1)
            try open([.playlists], "playlists")
            // CLA-222: Artists is a half screen like Playlists, with the selected artist's covers.
            var artists = s
            artists.artists = ["Artist 1", "Artist 2", "Hana & the Static Orchestra of the Night"].enumerated().map {
                Playlist(id: "applemusic:artist:\($0.offset)", name: $0.element, tracks: [])
            }
            artists.artistsLoaded = true
            artists.library.append(Playlist(id: "applemusic:artist:1", name: "", tracks: Array(s.library[0].tracks.prefix(3))))
            artists.loadedTracks.insert("applemusic:artist:1")
            artists.stack = [Frame(screen: .main), Frame(screen: .artists)]
            artists.stack[0].sel = 3; artists.top.sel = 1  // Now Playing is the first main menu row
            artists.artRow = .artist("applemusic:artist:1")
            artists.refreshArt()
            try renderPhone(artists, phone, "artists", artwork: art)
            try open([.playlists, .tracks(playlist: "spotify:playlist:a")], "songs", sel: 3)
            let settings = try open([.settings], "settings", sel: 2)
            // CLA-202 (Jason 12-12): the phone's screen is flat #fcfcfc, not the Mac's blue glass,
            // under the six rows, where the list is empty.
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
            for (x, y) in [(look.screen.midX, look.screen.maxY - 8), (look.screen.maxX - 12, look.screen.maxY - 40)] {
                let c = settings.rgb(Int(x), Int(y))
                #expect([c.r, c.g, c.b].allSatisfy { abs($0 - 252) <= 3 }, "\(phone.name) screen at \(Int(x)), \(Int(y)): \(c)")
            }
        }
    }

    /// CLA-220: Cover Flow with Apple Music playlists among the albums, and a playlist's song
    /// panel, at the three phone sizes.
    @Test func coverFlowWithPlaylistsAtThreeSizes() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let mixCover = try #require(Self.solidImage(red: 0.2, green: 0.45, blue: 0.85))
        let art = Artwork { $0.hasPrefix("pc") ? mixCover : cover }
        var s = phoneLibrary()
        let mix = (1...9).map { Track(id: "m\($0)", title: "Mix Song \($0)", artist: "Band \($0)", duration: 200) }
        s.library.removeAll { $0.id.hasPrefix("spotify:playlist:") }
        s.library.append(Playlist(id: "applemusic:playlist:chill", name: "Chill Mix", tracks: mix, coverID: "pc", largeCoverID: "pc-large"))
        s.library.append(Playlist(id: "applemusic:playlist:bare", name: "Bare List", tracks: []))
        s.loadedTracks.insert("applemusic:playlist:chill")
        let order = ["Aja", "Bare List", "Blue", "Chill Mix", "Clouds", "Dark Side", "Eno"]
        #expect(s.coverFlowAlbums.map(\.name) == order)
        for phone in Self.phones {
            var flow = s
            flow.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
            flow.top.sel = 3  // Chill Mix
            try renderPhone(flow, phone, "cover-flow-playlists", artwork: art)
            flow.top.sel = 1  // Bare List: no cover
            try renderPhone(flow, phone, "cover-flow-playlist-no-cover", artwork: art)
            flow.top.sel = 3
            flow.stack.append(Frame(screen: .albumPanel(album: "applemusic:playlist:chill")))
            flow.top.sel = 1
            try renderPhone(flow, phone, "cover-flow-playlist-panel", artwork: art)
        }
    }

    /// Step 7's check: the other screens on the phone (About, messages, setup), on the iPhone 16.
    @Test func thePhoneBodyWithItsOtherScreens() throws {
        let phone = Self.phones[1]
        var s = AppState(platform: .phone)
        s.deviceColor = .silver
        // No Pick Your Color: the phone's body is always black (Jason 13:52 JST 12-12).
        for (name, screen) in [("hello", Screen.hello), ("pick-music", .pickMusic)] {
            s.stack = [Frame(screen: screen)]
            try renderPhone(s, phone, name, time: 6)
        }
        // A fresh install loads its settings with `body.on` on by default: no Pick Your myPod and
        // no Body row on the phone; a Hello press starts the login over Hello.
        let defaults = try #require(UserDefaults(suiteName: "phone-fresh-\(UUID().uuidString)"))
        var fresh = AppState(platform: .phone)
        fresh.settings = Settings(from: defaults)
        fresh.service = .appleMusic  // as the store reads it on the phone
        #expect(!fresh.bodyOn && !fresh.rows(for: Frame(screen: .settings)).contains(.body))
        fresh.stack = [Frame(screen: .hello)]
        let env = Dependencies(now: { 1 }, random: { _ in 0 })
        _ = reduce(&fresh, .arrived, env)  // the phone shell sends it (#689)
        _ = reduce(&fresh, .select, env)  // the core tests check the login effect
        #expect(fresh.stack.count == 1 && fresh.top.screen == .hello)
        try renderPhone(fresh, phone, "hello-pressed", time: 6)
        let lib = phoneLibrary()
        func open(_ screens: [Screen], _ name: String, sel: Int = 0, _ change: (inout AppState) -> Void = { _ in }) throws {
            var next = lib
            next.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
            next.top.sel = sel
            change(&next)
            try renderPhone(next, phone, name)
        }
        try open([.settings, .about], "about")
        try open([.settings, .about], "about-status") { $0.top.off = AppState.aboutStatusStep }
        try open([.settings, .about, .licenses], "licenses")
        try open([.settings, .about, .licenses, .license(0)], "license-text")
        try open([.settings, .about, .noMail], "no-mail")
        try open([], "toast", sel: 1) { $0.toast = "Paused while you’re offline" }
        try open([.playlists], "loading") { $0.stack[1].loading = true }
    }
}
