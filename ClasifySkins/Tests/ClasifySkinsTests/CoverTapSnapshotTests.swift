import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-257: a tap on Now Playing's cover first puts Cover Flow and the album's song panel under
/// Now Playing. That step must show nothing: Now Playing before the tap and after it are the
/// same pixels, on the Mac's classic and on the phone. Then MENU flies the cover back.
extension PocketSnapshotTests {
    /// Apple Music, Now Playing over the Liked Songs list, playing a song of Clouds.
    func coverTapState(platform: Platform) -> AppState {
        var s = sampleState(platform: platform)
        s.service = .appleMusic; s.words = .appleMusic
        let names = ["Aja", "Blue", "Clouds", "Dark Side", "Eno"]
        s.library[0].tracks = names.enumerated().map { i, name in
            Track(id: "t\(i)", title: "Song \(i + 1)", artist: "Artist \(i)", duration: 200, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: name, artist: "Artist \(i)"))
        }
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: s.library[0].tracks))
        s.library.append(Playlist(id: "applemusic:album:2", name: "", tracks: [s.library[0].tracks[2]]))
        s.loadedTracks = [Playlist.likedSongsID, Playlist.libraryID, "applemusic:album:2"]
        s.playlistsLoaded = true
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t2")
        s.isPlaying = true
        s.t = 61
        s.stack = [Frame(screen: .main), Frame(screen: .tracks(playlist: Playlist.likedSongsID)), Frame(screen: .now)]
        return s
    }

    /// The first step of the tap, through the reducer.
    func tapped(_ s: AppState) -> AppState {
        var s = s
        reduce(&s, .nowCoverTap, Dependencies(now: { 100 }, random: { _ in 0 }))
        #expect(s.top.screen == .now && s.nowOverPanel && s.coverTapToken == 1)
        return s
    }

    /// The count of bytes that differ between two pictures of the same size.
    func differentBytes(_ a: Snapshot, _ b: Snapshot) -> Int {
        let x = a.bitmap, y = b.bitmap
        guard x.pixelsWide == y.pixelsWide, x.pixelsHigh == y.pixelsHigh, x.bytesPerRow == y.bytesPerRow,
            let p = x.bitmapData, let q = y.bitmapData
        else { return -1 }
        var count = 0
        for i in 0..<(x.bytesPerRow * x.pixelsHigh) where p[i] != q[i] { count += 1 }
        return count
    }

    /// Now Playing over the song panel once the panel's cover flew there (card AH), as on main:
    /// the flying cover stays drawn under Now Playing's cover. Only a waiting cover tap hides it.
    /// The same song plays, so the screen is the cover tap's but for that.
    func justLanded(platform: Platform) -> AppState {
        var s = coverTapState(platform: platform)
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow), Frame(screen: .albumPanel(album: "applemusic:album:2")), Frame(screen: .now)]
        s.stack[1].sel = 2
        return s
    }

    @Test func atTheLandingTheFlyingCoverIsDrawnAsOnMain() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        let phone = try #require(Self.phones.last)
        for platform in [Platform.mac, .phone] {
            let landed = justLanded(platform: platform)
            #expect(landed.nowOverPanel && landed.coverTapToken == nil)
            let tap = tapped(coverTapState(platform: platform))  // the same screen, with a tap waiting
            let name = platform == .mac ? "classic" : "pro-max"
            let a: Snapshot, b: Snapshot
            if platform == .mac {
                a = try render(landed, "cover-landed", artwork: art)
                b = try render(tap, "cover-landed-tap", artwork: art)
            } else {
                a = try renderPhone(landed, phone, "cover-landed", artwork: art)
                b = try renderPhone(tap, phone, "cover-landed-tap", artwork: art)
            }
            // They differ only where the flying cover's edge shows through Now Playing's cover.
            let differ = differentBytes(a, b)
            #expect(differ > 0 && differ < 12_000, "\(name): \(differ) bytes")
        }
    }

    @Test func theCoverTapsFirstStepShowsNothingOnTheClassic() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        let s = coverTapState(platform: .mac)
        let before = try render(s, "cover-tap-before", artwork: art)
        let after = try render(tapped(s), "cover-tap-after", artwork: art)
        #expect(differentBytes(before, after) == 0)
    }

    @Test func theCoverTapsFirstStepShowsNothingOnThePhone() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        let s = coverTapState(platform: .phone)
        let phone = try #require(Self.phones.last)  // Jason's Pro Max
        let before = try renderPhone(s, phone, "cover-tap-before", artwork: art)
        let after = try renderPhone(tapped(s), phone, "cover-tap-after", artwork: art)
        #expect(differentBytes(before, after) == 0)
    }
}
