import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1252 (Jason, build 177: "i believe we have a no ... policy"): the album screen draws no "…".
/// A text wider than its room stays on one line from the left, and its last 22 points fade out
/// (`FadeLine`); a text that fits is as before. Sideways and Duo: the strip's title and artist,
/// the open album's title and second line, and the song names (the playing row too).
/// 3x pictures `duo-inner-no-dots-<what>.png`.
@Suite @MainActor struct InnerNoDotsTests {
    let shots = InnerAlbumScreenSnapshotTests()
    static let longName = "Album 4 That's When You Know - Single (Deluxe Edition With Bonus Tracks)"
    static let longArtist = "Artist 4 And The Very Long Orchestra Of Many Friends From Every Corner Of The World Playing Tonight"
    static let longSong = "A Very Long Song Name That Cannot Fit Before The Time"

    // MARK: the check

    /// The brightest channel at a pixel, 0...255.
    func light(_ b: NSBitmapImageRep, _ x: Int, _ y: Int) -> Int {
        var p = [Int](repeating: 0, count: max(b.samplesPerPixel, 4))
        b.getPixel(&p, atX: x, y: y)
        return max(p[0], p[1], p[2])
    }

    /// How a drawn line ends inside `box` (design points): `end`, the right edge of its ink;
    /// `last`, the most light over its column's ground in its last 3 points; `body`, the same 26
    /// to 40 points before the end. Each column's ground is its darkest pixel, so a background
    /// that brightens to one side (the album's gradient, the strip's light) is not read as ink
    /// (the first Mac run of this check, on 8c156a3, ended every line at the box's edge).
    struct Ending { var end: Double, last: Int, body: Int, ground: Int }

    func ending(_ b: NSBitmapImageRep, _ box: CGRect, scale: Int = InnerAlbumScreenSnapshotTests.scale) -> Ending? {
        let k = Double(scale)
        let ys = Int(box.minY * k)..<Int(box.maxY * k), xs = Int(box.minX * k)..<Int(box.maxX * k)
        // Each column's most light over its own darkest pixel.
        var over: [Int: Int] = [:]
        for x in xs {
            var low = 255, high = 0
            for y in ys {
                let l = light(b, x, y)
                low = min(low, l)
                high = max(high, l)
            }
            over[x] = high - low
        }
        // The ink's right edge: the last column clearly over its ground.
        guard let endX = xs.reversed().first(where: { (over[$0] ?? 0) > 14 }) else { return nil }
        func most(_ from: Double, _ to: Double) -> Int {
            let lo = max(xs.lowerBound, endX - Int(to * k)), hi = max(xs.lowerBound, endX - Int(from * k))
            return (lo...hi).map { over[$0] ?? 0 }.max() ?? 0
        }
        return Ending(end: Double(endX + 1) / k, last: most(0, 3), body: most(26, 40), ground: 0)
    }

    /// The left edge of the rightmost piece of ink in `box` (a row's time), apart from ink on its
    /// left (the faded name) by at least `gap` points of no ink.
    func rightPiece(_ b: NSBitmapImageRep, _ box: CGRect, gap: Double = 4, scale: Int = InnerAlbumScreenSnapshotTests.scale) -> Double? {
        let k = Double(scale)
        let ys = Int(box.minY * k)..<Int(box.maxY * k), xs = Int(box.minX * k)..<Int(box.maxX * k)
        func ink(_ x: Int) -> Bool {
            var low = 255, high = 0
            for y in ys {
                let l = light(b, x, y)
                low = min(low, l)
                high = max(high, l)
            }
            return high - low > 60
        }
        var left: Int?, empty = 0
        for x in xs.reversed() {
            if ink(x) {
                left = x
                empty = 0
            } else if left != nil {
                empty += 1
                if Double(empty) >= gap * k { break }
            }
        }
        return left.map { Double($0) / k }
    }

    /// The line runs to `right` (within a space) and fades out there: its last 3 points are under
    /// 60 % of its body's light over the ground. A "…" ends in full-light dots.
    func fadesOut(_ e: Ending?, right: Double, _ what: String) {
        guard let e else { Issue.record("\(what): no ink"); return }
        let body = e.body - e.ground, last = e.last - e.ground
        #expect(body > 80, "\(what): no text before the end \(e)")
        #expect(Double(last) < 0.6 * Double(body), "\(what): the end is not faded (a \"…\"?) \(e)")
        // Up to a space short: the cut may fall in a word gap, under the faded end.
        #expect(e.end >= right - 8 && e.end <= right + 1, "\(what): the line does not run to its room's edge \(right): \(e)")
    }

    /// The check tells a fade from a "…": the same long line drawn both ways, 258 wide.
    @Test func theCheckSeesADotsEndAndAFadeEnd() throws {
        func draw<V: View>(_ v: V) throws -> NSBitmapImageRep {
            let view = v.foregroundStyle(Color.white).frame(width: 258, height: 25, alignment: .leading)
                .padding(10).background(Color.black)
            let r = ImageRenderer(content: view)
            r.scale = 3
            return NSBitmapImageRep(cgImage: try #require(r.cgImage))
        }
        let text = Text(Self.longName).font(.system(size: 20, weight: .bold))
        let dots = try draw(text.lineLimit(1).truncationMode(.tail))
        let fade = try draw(FadeLine(text))
        let box = CGRect(x: 10, y: 10, width: 258, height: 25)
        let d = try #require(ending(dots, box, scale: 3)), f = try #require(ending(fade, box, scale: 3))
        #expect(Double(d.last - d.ground) >= 0.6 * Double(d.body - d.ground), "the check misses a \"…\": \(d)")
        fadesOut(f, right: 268, "FadeLine")
    }

    // MARK: no tail cut left

    /// The Inner* skin files of the album screen this change owns hold no tail cut.
    @Test func noTailCutIsLeftInTheAlbumScreenFiles() throws {
        let pocket = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Sources/ClasifySkins/Pocket").standardized
        for file in ["InnerAlbumScreen.swift", "InnerSleeve.swift", "InnerStates.swift"] {
            let source = try String(contentsOf: pocket.appendingPathComponent(file), encoding: .utf8)
            #expect(!source.contains(".truncationMode(.tail)"), "\(file) still cuts a line with \"…\"")
        }
    }

    // MARK: the strip

    static func strip(_ name: String, artist: String) -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        let album = Album(id: "applemusic:album:4", name: name, artist: artist)
        s.library[0].tracks = s.library[0].tracks.map { t in
            t.album?.id == album.id ? Track(id: t.id, title: t.title, artist: t.artist, duration: t.duration,
                                            coverID: t.coverID, album: album) : t
        }
        return s
    }

    @Test func theStripsLongTitleAndArtistFadeAtTheRight() throws {
        for (m, size, what) in [(InnerMeasures.side, InnerAlbumScreenSnapshotTests.side, "side"),
                                (InnerMeasures.duo, InnerAlbumScreenSnapshotTests.duo, "duo")] {
            let s = Self.strip(Self.longName, artist: Self.longArtist)
            #expect(s.coverFlowAlbums[4].id == "applemusic:album:4", "the long album sorts at 4")
            let shot = try shots.render(s, place: 4, size: size, "no-dots-strip-\(what)")
            let left = Double(InnerTitle.inset), right = m.width - left
            let top = m.top + m.side + m.titleGap
            let title = CGRect(x: left - 4, y: top, width: right - left + 8, height: m.titleLine)
            fadesOut(ending(shot, title), right: right, "\(what) strip title")
            let artistTop = top + m.titleLine + m.subtitleGap
            fadesOut(ending(shot, CGRect(x: left - 4, y: artistTop, width: right - left + 8, height: m.artistLine)),
                     right: right, "\(what) strip artist")
        }
        // A short title stays centered.
        let short = try shots.render(Self.strip("Album 4", artist: "Artist 4"), place: 4, size: InnerAlbumScreenSnapshotTests.side,
                                     "no-dots-strip-short-side")
        let m = InnerMeasures.side, top = m.top + m.side + m.titleGap
        let e = try #require(ending(short, CGRect(x: 300, y: top, width: 356, height: m.titleLine)))
        #expect(e.end < m.center + 60 && e.end > m.center + 20, "short title not centered: \(e)")
    }

    // MARK: the open album

    /// Album 4 open with a long name and artist; song 2 has a long name, and song 3 (long too) plays.
    static func open() -> AppState {
        var s = InnerPageHeaderTests.opened(longName, artist: longArtist)
        s.library[0].tracks = s.library[0].tracks.map { t in
            t.id == "t4.1" || t.id == "t4.2"
                ? Track(id: t.id, title: longSong, artist: t.artist, duration: t.duration, coverID: t.coverID, album: t.album) : t
        }
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t4.2")
        s.isPlaying = true
        return s
    }

    @Test func theOpenAlbumsLongLinesFadeAtTheirRoom() throws {
        for (m, size, what) in [(InnerMeasures.side, InnerAlbumScreenSnapshotTests.side, "side"),
                                (InnerMeasures.duo, InnerAlbumScreenSnapshotTests.duo, "duo")] {
            let s = Self.open()
            let shot = try shots.render(s, place: 4, size: size, fold: 1, "no-dots-open-\(what)")
            let h = InnerPageHeader.of(m), page = m.spine, right = m.spine + m.songPage
            // The words' block: the Duo centers it under the top padding, the side puts it at the top.
            let block = h.titleLine + h.lineGap + h.lineLine
            let wordsTop = m.pagesTop + Double(h.top) + (m == .duo ? (Double(h.height - h.top) - Double(block)) / 2 : 0)
            let titleRight = right - Double(h.titleTrailing)
            fadesOut(ending(shot, CGRect(x: page + 4, y: wordsTop, width: titleRight - page, height: Double(h.titleLine))),
                     right: titleRight, "\(what) open title")
            let lineRight = right - Double(h.lineTrailing)
            fadesOut(ending(shot, CGRect(x: page + 4, y: wordsTop + Double(h.titleLine + h.lineGap), width: lineRight - page,
                                         height: Double(h.lineLine))),
                     right: lineRight, "\(what) second line")
            // Rows 2 (long) and 3 (long, playing): the name fades out `rowGap` before the time.
            for row in [1, 2] {
                let top = m.pagesTop + Double(h.height) + 2 + Double(row) * m.row
                let rowRight = right - Double(h.listTrailing) - 12
                // The time: the rightmost piece of ink (the name's faded end can reach into this box).
                let time = try #require(rightPiece(shot, CGRect(x: rowRight - 60, y: top + 8, width: 60, height: 28)),
                                        "\(what) row \(row + 1): no time")
                let nameRight = time - Double(h.rowGap)
                fadesOut(ending(shot, CGRect(x: page + 40, y: top + 10, width: nameRight - page - 40, height: 24)),
                         right: nameRight, "\(what) row \(row + 1)")
            }
        }
    }

    // MARK: pictures for the MATCH

    @Test func messageScreensAreWholeOnBothScreens() throws {
        let states = InnerStatesTests()
        _ = try states.render(InnerStatesTests.cantReach(), size: InnerAlbumScreenSnapshotTests.side, "no-dots-message-side")
        _ = try states.render(InnerStatesTests.cantReach(), "no-dots-message-duo")
        _ = try shots.render(Self.strip("Album 4", artist: "Artist 4"), place: 4, "no-dots-strip-short-duo")
    }
}
