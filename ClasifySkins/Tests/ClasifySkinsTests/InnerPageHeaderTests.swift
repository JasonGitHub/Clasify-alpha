import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-402, Jason's BUILD OK 15:54 JST 12-23 (sideways spec "Two squares and the new bar", part 1):
/// a phone on its side opens the album as two equal squares, cover 178 to 478 and song page 478
/// to 778, top 26; the Duo keeps its page. 3x pictures `duo-inner-two-squares-<what>.png`.
@Suite @MainActor struct InnerPageHeaderTests {
    let shots = InnerAlbumScreenSnapshotTests()
    /// Sorts where "Album 4" does (index 4 of the strip), so the taps and `place: 4` find it.
    static let long = "Album 4 With A Very Long Name That Runs Past The Keys Of The Page"
    static let size = InnerAlbumScreenSnapshotTests.side
    static let m = InnerMeasures.side
    static var right: Double { m.spine + m.songPage }  // 778

    /// Album 4 (12 songs) open in the middle, named `name` by `artist`, Shuffle on and Repeat on all.
    static func opened(_ name: String = long, artist: String = "Artist 4") -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        let album = Album(id: "applemusic:album:4", name: name, artist: artist)
        s.library[0].tracks = s.library[0].tracks.map { t in
            t.album?.id == album.id ? Track(id: t.id, title: t.title, artist: t.artist, duration: t.duration,
                                            coverID: t.coverID, album: album) : t
        }
        s.library[0].tracks += (1..<12).map { i in
            Track(id: "t4.\(i)", title: "Song \(i + 1)", artist: "a", duration: Double(150 + 13 * i), coverID: "c4", album: album)
        }
        s.loadedTracks.insert(album.id)  // #1259: its songs were read before, so they show at once
        _ = reduce(&s, .screenShape(.wide), InnerSleeveSnapshotTests.at(100))
        _ = reduce(&s, .flowTap(index: 4), InnerSleeveSnapshotTests.at(100))
        _ = reduce(&s, .flowTap(index: 4), InnerSleeveSnapshotTests.at(103))
        #expect(s.innerAlbum?.id == album.id && s.inner.open, "album 4 open in the middle")
        s.shuffle = true
        s.repeatMode = .all
        return s
    }

    /// The box, in design points, of the pixels whose darkest channel is over `level` inside `area`.
    func ink(_ b: NSBitmapImageRep, _ area: CGRect, level: Int = 200) -> CGRect? {
        let k = Double(InnerAlbumScreenSnapshotTests.scale)
        var box: CGRect?
        var p = [Int](repeating: 0, count: max(b.samplesPerPixel, 4))
        for y in Int(area.minY * k)..<Int(area.maxY * k) {
            for x in Int(area.minX * k)..<Int(area.maxX * k) {
                b.getPixel(&p, atX: x, y: y)
                guard min(p[0], p[1], p[2]) > level else { continue }
                let dot = CGRect(x: Double(x) / k, y: Double(y) / k, width: 1 / k, height: 1 / k)
                box = box.map { $0.union(dot) } ?? dot
            }
        }
        return box
    }

    func side(_ s: AppState, _ what: String) throws -> NSBitmapImageRep {
        try shots.render(s, place: Double(s.innerIndex), size: Self.size, fold: 1, "two-squares-\(what)")
    }






}
