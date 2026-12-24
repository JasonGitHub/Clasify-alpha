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

    @Test func theSidePagesAreTwoEqualSquaresAroundTheMiddle() {
        let m = Self.m
        #expect(m.pageSide == 300 && m.songPage == 300 && m.pagesLeft == 178 && m.pagesTop == 26 && m.spine == 478)
        #expect(m.spine == m.center && Self.right == 778)
        let h = InnerPageHeader.side
        #expect(h.height == 66 && h.titleSize == 20 && h.titleLine == 25 && h.lineSize == 13 && h.lineLine == 18)
        let titleX: Double = m.spine + Double(h.leading), titleWidth: Double = m.songPage - Double(h.leading + h.titleTrailing)
        #expect(titleX == 500 && titleWidth == 258)  // title x 500, 258 wide
        // #1252 (Jason's BUILD OK 00:16 JST 12-24): the title's line y 10 to 35, the second line's
        // y 40 to 58 and 174 wide (14 more free before Shuffle), the keys' middle y 49.
        #expect(h.top == 10 && h.lineGap == 5 && h.keysMid == 49)
        #expect(h.top + h.titleLine == 35 && h.top + h.titleLine + h.lineGap == 40 && h.top + h.titleLine + h.lineGap + h.lineLine == 58)
        let lineWidth: Double = m.songPage - Double(h.leading + h.lineTrailing)
        #expect(lineWidth == 174 && h.lineTrailing - h.titleTrailing == 84)
        let rowText: Double = m.spine + Double(h.listLeading + 8 + 24 + h.rowGap)
        #expect(rowText == 528)  // row text from x 528
        // The Duo keeps its page.
        let d = InnerPageHeader.duo
        #expect(d.height == 92 && d.top == 6 && d.leading == 28 && d.titleTrailing == 109 && d.lineTrailing == 109)
        #expect(d.keysTrailing == 22 && d.keysMid == 49 && d.keysGap == -1 && d.listLeading == 16 && d.listTrailing == 12 && d.rowGap == 12)
        #expect(InnerMeasures.duo.songPage == 450 && InnerMeasures.duo.spine == 475.5)
    }

    @Test func theKeysTitleAndRowsAreTheSpecs() throws {
        let m = Self.m, right = Self.right
        let shot = try side(Self.opened("Album 4"), "open")
        // Shuffle and Repeat on the second line's row: marks from x 693.5 to 735.5 + 23, top 64.9
        // (#1252: their middle 49 under the page's top 26, was 46).
        let keys = try #require(ink(shot, CGRect(x: 680, y: 50, width: right - 680, height: 43)), "no keys")
        #expect(abs(keys.minX - 693.5) <= 1.5 && abs(keys.maxX - 758.5) <= 1.5, "keys \(keys)")
        // Set #1243: the marks' 20.1 high frame, now 64.9 to 85; their ink is lower than the frame
        // (16.3 high on the Mac run of 8066aea, then 64.0 to 80.3), in the frame and in its middle.
        #expect(keys.minY >= 64.9 - 0.5 && keys.maxY <= 85 + 0.5 && abs(keys.midY - 74.95) <= 1.5, "keys \(keys)")
        // The title from x 500 (a bold A starts at its left edge), on the line from y 36 to 61.
        let title = try #require(ink(shot, CGRect(x: m.spine + 4, y: 33, width: 150, height: 31)), "no title")
        #expect(title.minX >= 500 && title.minX <= 502, "title \(title)")
        #expect(title.minY >= 36 && title.maxY <= 61, "title \(title)")
        // The second line on its line from y 66 to 84, its ink from x 500.
        let line = try #require(ink(shot, CGRect(x: 496, y: 64, width: 170, height: 22), level: 120), "no second line")
        #expect(line.minY >= 66 && line.maxY <= 84 && line.minX >= 500 && line.minX <= 502, "second line \(line)")
        // Row 2 ("Song 2"): its name from x 528; its time ends 8 + 12 in from the page's right edge.
        let row2 = m.pagesTop + 66 + 2 + 44
        let name = try #require(ink(shot, CGRect(x: 520, y: row2 + 8, width: 80, height: 28)), "no row 2 name")
        #expect(name.minX >= 528 && name.minX <= 530, "row 2 name \(name)")
        let time = try #require(ink(shot, CGRect(x: 700, y: row2 + 8, width: right - 700, height: 28), level: 140), "no row 2 time")
        #expect(time.maxX <= right - 20 && time.maxX >= right - 23, "row 2 time \(time)")
        // Row 5 is whole: its words show above the page's foot.
        let row5 = m.pagesTop + 66 + 2 + 4 * 44
        #expect(ink(shot, CGRect(x: 528, y: row5 + 8, width: 120, height: 28), level: 150) != nil, "row 5")
    }

    @Test func aLongTitleIsCutBeforeTheRightPadding() throws {
        let shot = try side(Self.opened(), "long-title")
        let title = try #require(ink(shot, CGRect(x: Self.m.spine + 4, y: 34, width: 292, height: 27)), "no title")
        // 258 wide from 500: ends by 758, at rest cut there with the fade (#1252), never "…".
        #expect(title.maxX <= 758 && title.maxX >= 758 - 25, "title ends \(title)")
    }

    @Test func aLongSecondLineDropsTheMinutesFirst() throws {
        let artist = "Artist 4 Long"
        let full = "\(artist) \u{00B7} 12 songs, 43 min", short = "\(artist) \u{00B7} 12 songs"
        let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        let room: Double = Self.m.songPage - Double(InnerPageHeader.side.leading + InnerPageHeader.side.lineTrailing)  // 174
        func width(_ s: String) -> Double { (s as NSString).size(withAttributes: [.font: font]).width }
        try #require(width(full) > room && width(short) < room - 6, "the case: \(width(full)), \(width(short)) in \(room)")
        let s = Self.opened("Album 4", artist: artist)
        #expect(Labels.innerPageLine("applemusic:album:4", in: s, counted: true) == full)
        #expect(Labels.innerPageLine("applemusic:album:4", in: s, counted: true, minutes: false) == short)
        let shot = try side(s, "long-artist")
        let line = try #require(ink(shot, CGRect(x: 496, y: 64, width: 180, height: 22), level: 120), "no second line")
        // The whole short line, not the long one cut with "…" at the keys.
        #expect(abs(line.maxX - (500 + width(short))) <= 3, "second line \(line), short \(500 + width(short))")
    }

    @Test func theSongsWaitShapesSitInTheSidePadding() throws {
        let m = Self.m, room = m.pageSide - 66
        let view = InnerSongsWait(since: 0, measures: m)
            .frame(width: m.songPage, height: room).background(Color.black)
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(InnerAlbumScreenSnapshotTests.scale)
        let shot = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        // First row: the number shape from 10 + 8 + 6, the time shape ends 8 + 12 from the right.
        let row = try #require(ink(shot, CGRect(x: 0, y: 2, width: m.songPage, height: 44), level: 20), "no shapes")
        #expect(abs(row.minX - 24) <= 1 && abs(row.maxX - (m.songPage - 20)) <= 1, "row \(row)")
        // The widest name (206) stays inside the page: the time shape keeps its place.
        let wide = try #require(ink(shot, CGRect(x: m.songPage - 60, y: 2 + 2 * 44, width: 60, height: 44), level: 20), "row 3")
        #expect(abs(wide.maxX - (m.songPage - 20)) <= 1, "row 3 \(wide)")
        // MATCH pictures: songs loading and songs that cannot be read, on its side.
        var s = InnerSleeveSnapshotTests.waiting()
        _ = try side(s, "songs-loading")
        let token = s.inner.songs?.token ?? -1
        _ = reduce(&s, .tracksLoaded(token: token, playlist: InnerSleeveSnapshotTests.mix, tracks: nil), InnerSleeveSnapshotTests.at(104))
        #expect(s.innerPage == .cantReach)
        _ = try side(s, "songs-cant-load")
    }

    @Test func onTheDuoALongTitleEndsBeforeTheKeys() throws {
        let m = InnerMeasures.duo, right = m.spine + m.songPage
        let shot = try shots.render(Self.opened(), place: 4, fold: 1, "page-duo")
        let title = try #require(ink(shot, CGRect(x: m.spine + 4, y: m.pagesTop + 6, width: 350, height: 40)), "no title")
        #expect(title.maxX <= right - 109 && title.maxX >= right - 125, "title ends \(title)")
    }
}
