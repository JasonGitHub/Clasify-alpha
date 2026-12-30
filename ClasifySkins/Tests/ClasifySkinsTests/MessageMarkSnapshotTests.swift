import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-372 (Jason "ok, build this" 01:49 JST 12-18; Designer 2's message-screens-build-spec.md):
/// on the iPhone, a screen with no list shows a grey mark and one line. The Mac keeps its title and
/// help line. Real-size pictures (2x and 1x; SE and Pro Max; White, Blue and dark) for Designer 2's
/// MATCH: `phone-<phone>-cla372-<case>-<glass>.png` (`-1x` for 1x).
extension PocketSnapshotTests {
    /// The spec's table: each case's screens, with an empty library.
    static let messageCases: [(name: String, stack: [Screen], error: Bool)] = [
        ("songs", [.main, .tracks(playlist: Playlist.songsID)], false),
        ("playlist", [.main, .playlists, .tracks(playlist: "applemusic:playlist:p.empty")], false),
        ("album", [.main, .albums, .tracks(playlist: "applemusic:album:9")], false),
        ("artists", [.main, .artists], false),
        ("albums", [.main, .albums], false),
        ("error", [.main, .tracks(playlist: Playlist.songsID)], true),
        ("error-half", [.main, .artists], true),
    ]

    /// The phone's library with nothing in it, on `stack` (the top frame failed with `error`).
    func emptyPhone(_ stack: [Screen], error: Bool = false, platform: Platform = .phone) -> AppState {
        var s = platform == .phone ? phoneLibrary() : sampleState(platform: platform)
        s.service = .appleMusic; s.words = .appleMusic
        s.library = []
        s.artists = []
        s.stack = stack.map { Frame(screen: $0) }
        s.stack[s.stack.count - 1].error = error
        return s
    }

    /// The marks and lines of the spec's table; Cover Flow, the song panel and loading keep the
    /// built message (no mark).

    /// The column as the mock's CSS: the glyph's top at its place in the box, the line's ink inside
    /// its 16 point line box 24 (half: 18) points under the box, the whole column centered. Drawn
    /// alone at 4x in a 300 x 300 (half: 150 x 300) frame on white.

    /// On the Mac the same empty screen keeps the title and help line: no mark color on the screen.

    /// Designer 2's MATCH: every row of the spec's table, Pro Max and SE, White and Dark, and
    /// Stay On's dimmed screen; 2x and 1x.
}
