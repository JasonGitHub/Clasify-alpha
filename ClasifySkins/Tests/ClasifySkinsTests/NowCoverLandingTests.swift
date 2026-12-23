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

    @Test func nowPlayingOverThePanelShowsNoSquareWhileTheSongsOwnCoverLoads() throws {
        let s = ownCoverLanded()
        #expect(s.nowOverPanel)
        // The album's cover in Cover Flow is the first song's, not the playing song's.
        let album = "applemusic:album:2"
        let flown = s.albumLargeCovers[album]
        #expect(flown == "L2", "the flown cover \(flown ?? "none")")
        let now = try #require(Labels.now(in: s))
        #expect(now.coverID == "c2-own" && now.largeCoverID == "L2-own")

        // Memory holds the album's covers (Cover Flow drew them), not the song's own: it loads.
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { id in id.hasSuffix("-own") ? nil : cover }
        let phone = try #require(Self.phones.last)  // Jason's Pro Max
        // The album's first song plays (the same cover IDs): the cover shows, today too.
        var first = s
        first.current = TrackRef(playlist: album, track: "t2")
        #expect(first.nowOverPanel)
        try expectCover(first, phone, "now-first-song-landed", art, "first song")
        // The song with its own cover: no square while its cover loads (RED before the fix).
        try expectCover(s, phone, "now-own-cover-landed", art, "own cover")
        // CTO on #1239: when the song's own cover failed, the square shows, as before the fix.
        let failed = Artwork({ id in id.hasSuffix("-own") ? nil : cover }, failed: { $0.hasSuffix("-own") })
        try expectCover(s, phone, "now-own-cover-failed", failed, "own cover failed", square: true)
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
    @Test func theFlownCoverStandsInOnlyForTheSquare() throws {
        let red = try #require(Self.solidImage(red: 1, green: 0, blue: 0))
        let blue = try #require(Self.solidImage(red: 0, green: 0, blue: 1))
        let flown = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let last = CoverArt.Shown(coverID: "a", image: red)
        var asked = 0
        func standIn() -> CGImage? { asked += 1; return flown }
        #expect(CoverArt.shown(fresh: blue, coverID: "b", pending: false, last: last, standIn: standIn) === blue)
        #expect(CoverArt.shown(fresh: nil, coverID: "b", pending: true, last: last, standIn: standIn) === red)
        #expect(CoverArt.shown(fresh: nil, coverID: "a", pending: false, last: last, standIn: standIn) === red)
        #expect(asked == 0, "no stand-in looked up while a cover shows")
        #expect(CoverArt.shown(fresh: nil, coverID: "b", pending: true, last: nil, standIn: standIn) === flown)
        #expect(CoverArt.shown(fresh: nil, coverID: "b", pending: false, last: last, standIn: standIn) === flown)
        #expect(CoverArt.shown(fresh: nil, coverID: nil, pending: false, last: last, standIn: standIn) == nil)
        #expect(CoverArt.shown(fresh: nil, coverID: "b", pending: false, last: nil) { nil } == nil)
    }
}
