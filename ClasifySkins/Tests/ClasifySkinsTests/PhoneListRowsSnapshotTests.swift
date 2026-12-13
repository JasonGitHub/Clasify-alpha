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

    @Test func thePhoneListsShowSixRows() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        let base = sixRowsLibrary()
        #expect(base.rows(for: Frame(screen: .albums)).count == 8 && base.rows(for: Frame(screen: .tracks(playlist: "applemusic:album:2"))).count == 9)
        let screens: [(String, [Screen])] = [
            ("songs", [.tracks(playlist: Playlist.likedSongsID)]),
            ("album-songs", [.albums, .tracks(playlist: "applemusic:album:2")]),
            ("albums", [.albums]),
        ]
        for phone in Self.phones where phone.name != "16" {
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
            for (name, path) in screens {
                for bar in [false, true] {
                    var s = base
                    s.nowPlayingBar = bar
                    s.stack = [Frame(screen: .main)] + path.map { Frame(screen: $0) }
                    s.top.sel = 5  // the 6th row: on screen with no scroll
                    #expect(s.shownRows == 6 && s.top.off == 0 && s.showsBar == bar, "\(phone.name) \(name)")
                    let shot = try renderPhone(s, phone, "six-rows-\(name)\(bar ? "-bar" : "")", artwork: art)
                    // The rows fill the list: 6 of (265.5 - the bar) / 6; 44.25 units with no bar.
                    let row = (PocketMeasures.phone.screenHeight - 19 - (bar ? Pocket.barHeight + 1 : 0)) / 6
                    func y(_ units: CGFloat) -> Int { Int(look.screen.minY + units * look.scale) }
                    let x = Int(look.screen.minX + 3 * look.scale)
                    #expect(shot.isBlue(x, y(19 + 5 * row + 2)), "\(phone.name) \(name): 6th row's top is selected")
                    #expect(shot.isBlue(x, y(19 + 6 * row - 2)), "\(phone.name) \(name): 6th row's bottom is selected")
                    #expect(!shot.isBlue(x, y(19 + 5 * row - 2)), "\(phone.name) \(name): 5th row is not")
                }
            }
        }
    }
}
