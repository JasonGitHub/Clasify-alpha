import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1232 (Jason 06:58 UTC 12-23, "Seems the cover flicker is back?"): a song played from Cover
/// Flow's song panel flies the album's cover to Now Playing. A library song can carry its own
/// cover ID, other than the album's cover in Cover Flow (`AppState.albumCoverIDs` takes the
/// first song's). Then, at the landing, Now Playing asks for the song's own cover, which is not
/// in memory yet, and showed the blue-grey square over the flown cover until it loaded.
extension PocketSnapshotTests {
    /// Clouds has two songs: "Song 3" gives the album its cover ("c2", large "L2"); "Song 3b",
    /// which plays, has its own cover IDs. Now Playing over the song panel, as after the flight.
    func ownCoverLanded() -> AppState {
        var s = sampleState(platform: .phone)
        s.service = .appleMusic; s.words = .appleMusic
        let names = ["Aja", "Blue", "Clouds", "Dark Side", "Eno"]
        var tracks = names.enumerated().map { i, name in
            Track(id: "t\(i)", title: "Song \(i + 1)", artist: "Artist \(i)", duration: 200, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: name, artist: "Artist \(i)"), largeCoverID: "L\(i)")
        }
        let album = "applemusic:album:2"
        let own = Track(id: "t2b", title: "Song 3b", artist: "Artist 2", duration: 200, coverID: "c2-own",
                        album: Album(id: album, name: "Clouds", artist: "Artist 2"), largeCoverID: "L2-own")
        tracks.append(own)
        s.library[0].tracks = tracks
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: tracks))
        s.library.append(Playlist(id: album, name: "", tracks: [tracks[2], own]))
        s.loadedTracks = [Playlist.likedSongsID, Playlist.libraryID, album]
        s.playlistsLoaded = true
        s.current = TrackRef(playlist: album, track: "t2b")
        s.isPlaying = true
        s.t = 61
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow), Frame(screen: .albumPanel(album: album)), Frame(screen: .now)]
        s.stack[1].sel = 2
        s.artRow = .nowPlaying
        s.refreshArt()
        return s
    }


    /// Now Playing's cover is the orange test cover at its top, middle and bottom, not the
    /// square's blue-grey (#d5dee8 to #a9b8c8).
    /// With `square`, the square instead.
    func expectCover(_ s: AppState, _ phone: Phone, _ name: String, _ art: Artwork, _ what: String, square: Bool = false) throws {
        let shot = try renderPhone(s, phone, name, artwork: art)
        let m = PocketMeasures.phone
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: m.screenHeight)
        func at(_ x: CGFloat, _ y: CGFloat) -> (Int, Int) {
            (Int((look.screen.minX + x * look.scale).rounded()), Int((look.screen.minY + y * look.scale).rounded()))
        }
        let mid = m.nowCoverLeft + m.nowCoverSide / 2
        // The square: only near its top, away from its white notes.
        for dy in square ? [12.0] : [12.0, m.nowCoverSide / 2, m.nowCoverSide - 12] {
            let p = at(mid, 19 + m.nowCoverTop + dy)
            let c = shot.rgb(p.0, p.1)
            if square {
                #expect(c.b > c.r && c.r > 150, "\(what): square at \(Int(dy)) units under its top: \(c)")
            } else {
                #expect(c.r > 180 && c.b < 120, "\(what): cover at \(Int(dy)) units under its top: \(c)")
            }
        }
    }

    /// Codex on #1239: the flown cover stands in only where the square would show. The next
    /// song's load keeps the last song's cover, as before; a song with no cover keeps the square.
}
