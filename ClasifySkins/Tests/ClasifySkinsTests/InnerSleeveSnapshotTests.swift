import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Skins 2 (#1170): the open album on the Duo's inner display, as a record sleeve: the cover on
/// the left page, the songs on the right. 3x pictures for the MATCH (`duo-inner-<what>.png`):
/// half way open, open, open with a song playing, songs loading, songs that cannot be read.
@Suite @MainActor struct InnerSleeveSnapshotTests {
    let shots = InnerAlbumScreenSnapshotTests()
    static func at(_ t: Double) -> Dependencies { Dependencies(now: { t }, random: { _ in 0 }) }
    static let mix = "p.mix"

    /// Album 4 in the middle with 12 songs, wide, its page open (as the reducer opens it).
    static func opened() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        let album = Album(id: "applemusic:album:4", name: "Album 4", artist: "Artist 4")
        let more = (1..<12).map { i in
            Track(id: "t4.\(i)", title: "Song \(i + 1)", artist: "a", duration: Double(150 + 13 * i), coverID: "c4", album: album)
        }
        s.library[0].tracks += more
        s.loadedTracks.insert(album.id)  // #1259: its songs were read before, so they show at once
        _ = reduce(&s, .screenShape(.wide), at(100))
        _ = reduce(&s, .flowTap(index: 4), at(100))  // to the middle
        _ = reduce(&s, .flowTap(index: 4), at(103))  // opens
        return s
    }

    /// A playlist with no songs read yet, in the middle and open: its page waits for them.
    static func waiting() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        s.library.append(Playlist(id: mix, name: "Road Mix", tracks: []))
        s.coverFlowShows = .all
        _ = reduce(&s, .screenShape(.wide), at(100))
        let i = s.coverFlowAlbums.firstIndex { $0.id == mix } ?? 0
        _ = reduce(&s, .flowTap(index: i), at(100))
        _ = reduce(&s, .flowTap(index: i), at(103))
        return s
    }

    func sum(_ c: (r: Int, g: Int, b: Int)) -> Int { c.r + c.g + c.b }



    /// Codex on #1211: with only the strip's small copy in memory (no full cover yet), the open
    /// sleeve shows that copy, not the empty cover.

    /// Codex on #1211: a song of album 4 that plays from another list (here a Liked list) opens
    /// album 4 (`innerPlayingAlbum`), so its row is lit there too.

    /// Codex on #1211: with Reduce Motion the wait's timeline does not run, so it must still be
    /// asked to draw once the shapes are due, or the page stays blank.

}
