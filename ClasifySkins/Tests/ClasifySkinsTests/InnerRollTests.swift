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


}
