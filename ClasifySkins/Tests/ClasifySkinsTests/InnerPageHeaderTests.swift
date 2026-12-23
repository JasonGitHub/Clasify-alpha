import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-402 (Designer 2's measure of the first build): a phone on its side draws the song page's
/// header with the sideways mock's sizes, not the Duo's. 3x pictures `duo-inner-page-<what>.png`.
@Suite @MainActor struct InnerPageHeaderTests {
    let shots = InnerAlbumScreenSnapshotTests()
    /// Sorts where "Album 4" does (index 4 of the strip), so the taps and `place: 4` find it.
    static let long = "Album 4 With A Very Long Name That Runs Past The Keys Of The Page"

    /// Album 4 (12 songs) open in the middle, named `name`, Shuffle on and Repeat on all.
    static func opened(_ name: String = long) -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        let album = Album(id: "applemusic:album:4", name: name, artist: "Artist 4")
        s.library[0].tracks = s.library[0].tracks.map { t in
            t.album?.id == album.id ? Track(id: t.id, title: t.title, artist: t.artist, duration: t.duration,
                                            coverID: t.coverID, album: album) : t
        }
        s.library[0].tracks += (1..<12).map { i in
            Track(id: "t4.\(i)", title: "Song \(i + 1)", artist: "a", duration: Double(150 + 13 * i), coverID: "c4", album: album)
        }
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

    @Test func theSizesAreTheMocks() {
        let duo = InnerPageHeader.of(.duo), side = InnerPageHeader.of(.side)
        #expect(duo.height == 92 && duo.titleSize == 22 && duo.lineSize == 14 && duo.leading == 28 && duo.wordsTrailing == 109)
        #expect(side.height == 66 && side.titleSize == 20 && side.lineSize == 13 && side.leading == 26 && side.wordsTrailing == 105)
        // Five rows of 44 (2 under the header) fit whole under the sideways header.
        #expect(2 + 5 * 44 <= InnerMeasures.side.pageSide - side.height)
    }

    @Test func onItsSideTheHeaderTheKeysAndTheWordsAreTheSidewaysMocks() throws {
        let m = InnerMeasures.side, right = m.spine + m.songPage  // 830
        let shot = try shots.render(Self.opened(), place: 4, size: InnerAlbumScreenSnapshotTests.side, fold: 1, "page-side")
        // Shuffle and Repeat (both on, white): Shuffle's mark from x 746.7, the marks' top at 52.7.
        let keys = try #require(ink(shot, CGRect(x: 730, y: 30, width: right - 731, height: 60)), "no keys")
        #expect(abs(keys.minX - 746.7) <= 1.5 && abs(keys.minY - 52.7) <= 1.5, "keys \(keys)")
        // The long title: from 26 right of the spine, cut with "…" before 105 from the page's right edge.
        // The cut falls between letters, so its ink may end up to about one letter (here 17) short.
        let title = try #require(ink(shot, CGRect(x: m.spine + 4, y: m.pagesTop + 4, width: 300, height: 34)), "no title")
        #expect(title.minX >= m.spine + 26 && title.minX <= m.spine + 29, "title starts \(title)")
        #expect(title.maxX <= right - 105 && title.maxX >= right - 130, "title ends \(title)")
        // Row 5 is whole: its words show above the page's foot (header 66, rows 44, 2 under it).
        let row5 = m.pagesTop + 66 + 2 + 4 * 44
        #expect(ink(shot, CGRect(x: m.spine + 40, y: row5 + 8, width: 200, height: 28), level: 150) != nil, "row 5")
    }

    @Test func onTheDuoALongTitleEndsBeforeTheKeys() throws {
        let m = InnerMeasures.duo, right = m.spine + m.songPage
        let shot = try shots.render(Self.opened(), place: 4, fold: 1, "page-duo")
        let title = try #require(ink(shot, CGRect(x: m.spine + 4, y: m.pagesTop + 6, width: 350, height: 40)), "no title")
        #expect(title.maxX <= right - 109 && title.maxX >= right - 125, "title ends \(title)")
        _ = try shots.render(Self.opened("Album 4"), place: 4, size: InnerAlbumScreenSnapshotTests.side, fold: 1, "page-side-short")
    }
}
