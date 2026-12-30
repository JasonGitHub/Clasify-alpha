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
    func renderPhone(_ state: AppState, _ phone: Phone, _ name: String, artwork: Artwork = .none, time: Double = 1,
                     paneFollowsScreenGlass: Bool = true) throws -> Snapshot {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.paneFollowsScreenGlass, paneFollowsScreenGlass)  // CLA-227: the open point's two forms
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
        // First run "Fade in": the phone's Hello is the dark screen with the silk, with no title bar.
        let darkHello = state.top.screen == .hello && state.firstRunFade
        #expect(shot.isDark(Int(look.screen.minX) + 4, Int(look.screen.minY) + 4) == darkHello, "\(phone.name) \(name): title bar")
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


    /// CLA-220: Cover Flow with Apple Music playlists among the albums, and a playlist's song
    /// panel, at the three phone sizes.

    /// Step 7's check: the other screens on the phone (About, messages, setup), on the iPhone 16.
}
