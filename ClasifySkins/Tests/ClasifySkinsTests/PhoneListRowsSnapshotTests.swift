import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// "iPhone lists 6 rows" (Jason's OK 01:48 JST 12-14): on the iPhone, the song lists, an album's
/// songs and the Albums list (the split screen with the covers) show 6 two-line rows of 44.25
/// units with no bar. The Mac keeps 5 (its pictures do not change). PNGs for Designer 2's MATCH:
/// `phone-<phone>-six-rows-<screen>.png`.
extension PocketSnapshotTests {
    /// The phone's library with 8 albums, so Albums has more rows than show; Clouds has 9 songs.
    func sixRowsLibrary() -> AppState {
        var s = phoneLibrary()
        let more = ["Fade", "Gold", "Haze"].enumerated().map { i, name in
            Track(id: "v\(i)", title: "Tune \(i + 1)", artist: "Band \(i)", duration: 200, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i + 5)", name: name, artist: "Band \(i)"))
        }
        s.library[0].tracks += more
        if let i = s.library.firstIndex(where: { $0.id == Playlist.libraryID }) { s.library[i].tracks = s.library[0].tracks }
        let clouds = s.library[0].tracks.filter { $0.album?.id == "applemusic:album:2" }
        s.library.append(Playlist(id: "applemusic:album:2", name: "", tracks: clouds))
        s.loadedTracks.insert("applemusic:album:2")
        return s
    }

}
