import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1252 (Jason's BUILD OK 00:16 JST 12-24): the open album's title and second line roll with Now
/// Playing's rule when too long (sideways and Duo), title first; the second line drops the minutes
/// first; Reduce Motion: no roll, only the fade. 3x MATCH pictures `duo-inner-roll-<what>.png`.
/// The restart at each open is in the code: `RollLines` keeps its start in `@State`, the song page
/// is made new at each open (it is not drawn while turned away) and the roll has the album's `.id`;
/// a song change keeps the same view. A live-window test of it ran beside
/// `ReduceMotionOffMoveTests`, which then failed twice on the Mac (e6392f0), so it was taken out.
@MainActor @Suite struct InnerRollTests {
    let shots = InnerAlbumScreenSnapshotTests()
    static let single = "Album 4 That's When You Know - Single"

    static func words(_ s: AppState, _ m: InnerMeasures) throws -> (title: (width: Double, room: Double), line: (text: String, width: Double, room: Double)) {
        let album = try #require(s.innerAlbum)
        return InnerSongPage.words(s, album, look: s.innerPage, measures: m)
    }

    /// The header's title band and second line band of the song page, in design points.
    static func bands(_ m: InnerMeasures) -> (title: CGRect, line: CGRect) {
        let h = InnerPageHeader.of(m)
        let block = Double(h.titleLine + h.lineGap + h.lineLine)
        let top = m.pagesTop + Double(h.top) + (m == .duo ? (Double(h.height - h.top) - block) / 2 : 0)
        let left = m.spine + 2, width = m.songPage - 4
        return (CGRect(x: left, y: top, width: width - Double(h.titleTrailing), height: Double(h.titleLine)),
                CGRect(x: left, y: top + Double(h.titleLine + h.lineGap), width: width - Double(h.lineTrailing), height: Double(h.lineLine)))
    }

    /// The bytes of `area` (design points) of a `scale` x picture.
    static func pixels(_ b: NSBitmapImageRep, _ area: CGRect, scale: Double = Double(InnerAlbumScreenSnapshotTests.scale)) -> [Int] {
        var out: [Int] = []
        var p = [Int](repeating: 0, count: max(b.samplesPerPixel, 4))
        for y in Int(area.minY * scale)..<Int(area.maxY * scale) {
            for x in Int(area.minX * scale)..<Int(area.maxX * scale) {
                b.getPixel(&p, atX: x, y: y)
                out.append(p[0] + p[1] + p[2])
            }
        }
        return out
    }

    @Test func aSingleTitleRollsAndItsSecondLineFits() throws {
        // Jason's album: "That's When You Know - Single" is longer than the 258 room; its second line fits.
        let m = InnerMeasures.side
        let s = InnerPageHeaderTests.opened(Self.single, artist: "Ann")
        let w = try Self.words(s, m)
        try #require(w.title.width > w.title.room, "the case: \(w.title.width) in \(w.title.room)")
        #expect(w.title.room == 258 && w.line.room == 174 && w.line.width <= w.line.room && w.line.text.hasSuffix(" min"))
        let move = 1.5 + Labels.nowScrollSeconds(width: w.title.width) / 2
        let rest = try shots.render(s, place: 4, size: InnerAlbumScreenSnapshotTests.side, fold: 1, reduceMotion: false, "roll-single-rest")
        let moved = try shots.render(s, place: 4, size: InnerAlbumScreenSnapshotTests.side, fold: 1, time: move, reduceMotion: false,
                                     "roll-single-title-moves")
        let b = Self.bands(m)
        #expect(Self.pixels(rest, b.title) != Self.pixels(moved, b.title), "the title moves")
        #expect(Self.pixels(rest, b.line) == Self.pixels(moved, b.line), "a line that fits does not move")
        _ = try shots.render(InnerPageHeaderTests.opened("Album 4"), place: 4, size: InnerAlbumScreenSnapshotTests.side, fold: 1,
                             reduceMotion: false, "roll-short")
    }

    @Test func longTitleAndArtistTakeTurnsOnBothScreens() throws {
        for (m, size, what) in [(InnerMeasures.side, InnerAlbumScreenSnapshotTests.side, "side"),
                                (InnerMeasures.duo, InnerAlbumScreenSnapshotTests.duo, "duo")] {
            let s = InnerNoDotsTests.open()
            let w = try Self.words(s, m)
            // The second line dropped the minutes, and is still too long: it rolls too.
            #expect(!w.line.text.hasSuffix(" min") && w.line.width > w.line.room && w.title.width > w.title.room, "\(what)")
            let titleTurn = Labels.nowTurn(width: w.title.width)
            let titleMoves = 1.5 + Labels.nowScrollSeconds(width: w.title.width) / 2
            let lineMoves = titleTurn + 1.5 + Labels.nowScrollSeconds(width: w.line.width) / 2
            func shot(_ time: Double?, _ reduce: Bool, _ name: String) throws -> NSBitmapImageRep {
                try shots.render(s, place: 4, size: size, fold: 1, time: time, reduceMotion: reduce, "roll-\(what)-\(name)")
            }
            let rest = try shot(nil, false, "rest"), first = try shot(titleMoves, false, "title-moves")
            let second = try shot(lineMoves, false, "line-moves"), still = try shot(titleMoves, true, "reduce-motion")
            let b = Self.bands(m)
            let restTitle = Self.pixels(rest, b.title), restLine = Self.pixels(rest, b.line)
            // Title first: in its move the second line waits at the left.
            #expect(Self.pixels(first, b.title) != restTitle && Self.pixels(first, b.line) == restLine, "\(what): title's turn")
            // Then the second line's turn: the title rests at the left.
            #expect(Self.pixels(second, b.title) == restTitle && Self.pixels(second, b.line) != restLine, "\(what): second line's turn")
            // Reduce Motion: no roll at any time, only the fade.
            #expect(Self.pixels(still, b.title) == restTitle && Self.pixels(still, b.line) == restLine, "\(what): Reduce Motion")
        }
    }
}
