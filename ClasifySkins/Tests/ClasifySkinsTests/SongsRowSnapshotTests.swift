import ClasifyCore
import Testing

@testable import ClasifySkins

/// CLA-223: the Settings row "Library" (CLA-250: was "Songs"), after Repeat, on Apple Music: "All" (the default) or
/// "Library Only"; and the Songs list with All, which also has the playlists' songs. Pictures
/// for the design review: `settings-songs-row*.png` and `songs-row-list.png` (Mac), and
/// `phone-<phone>-settings-songs-row.png` and `phone-<phone>-songs-row-list.png`.
extension PocketSnapshotTests {
    /// Songs from the library and from a playlist only, in title order, as the `Library` gives them.
    static let mergedSongs = [
        Track(id: "applemusic:song:1", title: "Aja", artist: "Steely Dan", duration: 200),
        Track(id: "applemusic:song:2", title: "Blue", artist: "Joni Mitchell", duration: 200),
        Track(id: "applemusic:song:3", title: "Clouds", artist: "Joni Mitchell", duration: 200),  // a playlist's only
        Track(id: "applemusic:song:4", title: "Dreams", artist: "Fleetwood Mac", duration: 200),
        Track(id: "applemusic:song:5", title: "Everyday", artist: "Buddy Holly", duration: 200),  // a playlist's only
        Track(id: "applemusic:song:6", title: "Fast Car", artist: "Tracy Chapman", duration: 200),
    ]

    /// The state with the Songs list (All) open: the merged list read.
    static func mergedSongsOpen(_ s: inout AppState) {
        s.library.append(Playlist(id: Playlist.allSongsID, name: "", tracks: mergedSongs))
        s.loadedTracks.insert(Playlist.allSongsID)
        s.stack = [Frame(screen: .main), Frame(screen: .tracks(playlist: Playlist.allSongsID))]
        s.top.sel = 2
    }


}
