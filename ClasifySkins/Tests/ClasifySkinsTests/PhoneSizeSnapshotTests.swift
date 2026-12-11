import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-202: a survey, not a spec. It draws the built screens on the iPhone design's taller
/// LCD, 300 x 284.5 (Jason 23:39 JST 12-11), so a person can see which screens fit as they are
/// and which need a new layout. It changes no view. The PNGs go to `SNAPSHOT_DIR` as
/// `phone-size-*`. Remove it when the phone layouts are built and have their own tests.
extension PocketSnapshotTests {
    static let phoneSize = CGSize(width: 300, height: 284.5)

    /// The LCD alone, with no body, at the phone design's size.
    func phoneSize(_ state: AppState, _ name: String, artwork: Artwork = .none, time: Double = 1) throws {
        let screen = PocketScreen(state: state, bezel: false)
            .environment(\.pocketMeasures, PocketMeasures(screenHeight: Self.phoneSize.height))
            .environment(\.artwork, artwork)
            .environment(\.animationTime, time)
            .frame(width: Self.phoneSize.width, height: Self.phoneSize.height)
            .clipped()
        let renderer = ImageRenderer(content: screen)
        renderer.scale = CGFloat(Snapshot.scale)
        let image = try #require(renderer.cgImage)
        #expect(image.width == Int(Self.phoneSize.width) * Snapshot.scale)
        #expect(image.height == Int(Self.phoneSize.height * CGFloat(Snapshot.scale)))
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-size-\(name).png"))
        }
    }

    /// The phone's library: Apple Music, with albums so Cover Flow and Albums have covers.
    func phoneState() -> AppState {
        var s = sampleState(platform: .phone)
        s.service = .appleMusic; s.words = .appleMusic
        let albums = ["Aja", "Blue", "Clouds", "Dark Side", "Eno"]
        s.library[0].tracks = albums.enumerated().map { i, name in
            Track(id: "t\(i)", title: "Song \(i + 1)", artist: "Artist \(i)", duration: 200, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: name, artist: "Artist \(i)"))
        }
        s.loadedTracks = [Playlist.likedSongsID, "spotify:playlist:a"]
        s.playlistsLoaded = true
        return s
    }

    @Test func theBuiltScreensOnThePhoneSizeLCD() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        var s = AppState(platform: .phone)
        s.deviceColor = .silver
        for (name, screen) in [("hello", Screen.hello), ("color", .color), ("pick-music", .pickMusic)] {
            s.stack = [Frame(screen: screen)]
            try phoneSize(s, name, time: 6)
        }
        s = AppState(platform: .phone)
        s.deviceColor = .silver
        s.restoring = false
        try phoneSize(s, "login")

        s = phoneState()
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t2")
        s.isPlaying = true
        s.t = 61
        s.top.sel = 1
        s.artRow = .nowPlaying
        s.refreshArt()
        try phoneSize(s, "main", artwork: art)
        s.albumArt = .off
        try phoneSize(s, "main-no-art", artwork: art)
        s.albumArt = .all

        func open(_ screens: [Screen], _ name: String, sel: Int = 1, _ change: (inout AppState) -> Void = { _ in }) throws {
            var next = s
            next.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
            next.top.sel = sel
            change(&next)
            try phoneSize(next, name, artwork: art)
        }
        try open([.playlists], "playlists")
        try open([.playlists, .tracks(playlist: "spotify:playlist:a")], "songs", sel: 3)
        try open([.albums], "albums")
        try open([.now], "now", sel: 0)
        try open([.settings], "settings", sel: 2)
        try open([.settings, .about], "about", sel: 0)
        try open([.settings, .about], "about-status", sel: 0) { $0.top.off = AppState.aboutStatusStep }
        try open([.settings, .about, .licenses], "licenses", sel: 0)
        try open([.settings, .about, .licenses, .license(0)], "license-text", sel: 0)
        try open([.settings, .about, .noMail], "no-mail", sel: 0)
        try open([], "toast", sel: 1) { $0.toast = "Paused while you’re offline" }
        try open([.playlists], "loading", sel: 0) { $0.stack[1].loading = true }

        // Cover Flow and Albums take their albums from the Spotify sample library, as in
        // `coverFlowShowsTheMiddleAlbumAndTheLetter`: the screens are the same for both services.
        s = sampleState()
        let names = ["Aja", "Blue", "Clouds", "Dark Side", "Eno"]
        s.library[0].tracks = names.enumerated().map { i, name in
            Track(id: "t\(i)", title: "Song \(i + 1)", artist: "Artist \(i)", duration: 200, coverID: "c\(i)",
                  album: Album(id: "spotify:album:\(i)", name: name, artist: "Artist \(i)"))
        }
        s.library[0].tracks += (0..<8).map { i in
            Track(id: "u\(i)", title: "Track \(i + 1)", artist: "Artist 2", duration: 200, coverID: "c2",
                  album: Album(id: "spotify:album:2", name: "Clouds", artist: "Artist 2"))
        }
        try open([.coverFlow], "cover-flow", sel: 2)
        try open([.coverFlow, .albumPanel(album: "spotify:album:2")], "cover-flow-panel", sel: 1)
        try open([.albums], "albums-list", sel: 1)
    }
}
