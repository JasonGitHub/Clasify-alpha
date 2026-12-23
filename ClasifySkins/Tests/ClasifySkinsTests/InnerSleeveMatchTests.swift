import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Designer 2's MATCH on 2f7dcbb (#1211), the gaps against the mock, each as a pixel test; and
/// the pictures asked for: the open album with a many-coloured cover, and a film of the open.
@Suite @MainActor struct InnerSleeveMatchTests {
    let shots = InnerAlbumScreenSnapshotTests()
    let m = InnerMeasures.duo

    /// The brightest white in the song titles' column (`spine + 56` to `+ 200`), between `top`
    /// and `bottom`: the numbers and times are left out.
    func titleLight(_ b: NSBitmapImageRep, _ top: Double, _ bottom: Double) -> Int {
        var most = 0
        for y in stride(from: top, to: bottom, by: 1) {
            for x in stride(from: m.spine + 56, to: m.spine + 200, by: 1) {
                let c = shots.rgb(b, x, y)
                most = max(most, min(c.r, c.g, c.b))
            }
        }
        return most
    }

    /// A. The mock's `#list` mask: the list fades out over its last 36 points. Row 8 lies in
    /// them; the same part of its title is dimmer than in row 2.
    @Test func theSongListFadesOutOverItsLast36Points() throws {
        let shot = try shots.render(InnerSleeveSnapshotTests.opened(), place: 4, fold: 1, "open")
        let rows = m.pagesTop + 92 + 2
        // The lower part of each title (24 to 30 under the row's top): row 8 is then 24 to 30
        // above the page's foot, where the mask lets through about half.
        let head = titleLight(shot, rows + 44 + 24, rows + 44 + 30), foot = titleLight(shot, rows + 7 * 44 + 24, rows + 7 * 44 + 30)
        print("Inner list foot: row 2 \(head), row 8 \(foot)")
        #expect(Double(foot) < Double(head) * 0.8, "the list does not fade at its foot: row 8 \(foot), row 2 \(head)")
    }

    /// B. On the open cover only the spine shade shows (the mock's `#face::after`: black .34 at
    /// the spine, .08 at 40 % of 34 points, none at 34), the same from top to bottom. The song
    /// page's shadow lies behind both pages. The shade's strength is read against the same
    /// picture's cover 45 points from the spine, in the picture's own color space, where it is
    /// blended (4d162ff: through sRGB the ratios bent by about 0.02).
    @Test func theCoverPageAtTheSpineHasOnlyTheSpineShade() throws {
        let shot = try shots.render(InnerSleeveSnapshotTests.opened(), place: 4, fold: 1, "open")
        func raw(_ x: Double, _ y: Double) -> [Double] {
            let c = shot.colorAt(x: Int(x * Double(InnerAlbumScreenSnapshotTests.scale)),
                                 y: Int(y * Double(InnerAlbumScreenSnapshotTests.scale))) ?? .clear
            return [Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent)]
        }
        func spec(_ off: Double) -> Double {
            let t = off / 34
            return t < 0.4 ? 0.34 + (0.08 - 0.34) * t / 0.4 : max(0, 0.08 * (1 - (t - 0.4) / 0.6))
        }
        var worst = 0.0
        for y in [m.pagesTop + 20, m.pagesTop + m.pageSide / 2, m.pagesTop + m.pageSide - 20] {
            let base = raw(m.spine - 45, y)
            for off in [2.0, 6, 12, 20, 30] {
                let got = raw(m.spine - off, y)
                for i in 0..<3 where base[i] > 0.2 {
                    let shade = 1 - got[i] / base[i]
                    worst = max(worst, abs(shade - spec(off)))
                    if abs(shade - spec(off)) > 0.03 { print("Inner spine: \(off) left at y \(y): shade \(shade) over \(spec(off))") }
                }
            }
        }
        print("Inner spine shade: off by \(worst)")
        #expect(worst <= 0.03, "more than the spine shade on the cover: off by \(worst)")
    }

    /// C. Half way open, the side covers fade out as one picture: where they lie over each other,
    /// the one in front hides the one behind, as when they are solid.
    @Test func asTheAlbumOpensTheSideCoversFadeAsOnePicture() throws {
        let s = InnerSleeveSnapshotTests.opened(), fold = 0.5
        let fade = InnerStripPose.sideOpacity(open: fold)
        let solid = try shots.render(s, place: 4, fold: fold, openFade: .none, "open-half-solid")
        let bare = try shots.render(s, place: 4, fold: fold, openFade: .hidden, "open-half-bare")
        func off(_ shot: NSBitmapImageRep) -> Int {
            var worst = 0
            for x in stride(from: 20.0, through: 120, by: 4) {
                let y = m.top + m.side / 2, a = shots.rgb(solid, x, y), b = shots.rgb(bare, x, y), got = shots.rgb(shot, x, y)
                func mix(_ s: Int, _ b: Int) -> Int { Int((Double(b) + Double(s - b) * fade).rounded()) }
                worst = max(worst, abs(got.r - mix(a.r, b.r)), abs(got.g - mix(a.g, b.g)), abs(got.b - mix(a.b, b.b)))
            }
            return worst
        }
        let one = off(try shots.render(s, place: 4, fold: fold, "open-half"))
        let each = off(try shots.render(s, place: 4, fold: fold, openFade: .eachCover, "open-half-each"))
        print("Inner open fade: as one picture off by \(one), each cover off by \(each)")
        #expect(one <= 4, "the side covers do not fade as one picture: off by \(one)")
        #expect(each > 4, "the test does not see covers through each other: off by \(each)")
    }

    /// The ink of row `row`'s time, in points of full ink: how much brighter than the row's own
    /// background its pixels are, over the most the time's white 60 % can add there (a lit row's
    /// lighter background leaves less room, a5c0573: 11128 over 13241 for the same font).
    func timeInk(_ b: NSBitmapImageRep, row: Int) -> Double {
        let top = m.pagesTop + 92 + 2 + Double(row) * 44
        let c0 = shots.rgb(b, m.spine + 370, top + 22), ground = min(c0.r, c0.g, c0.b)
        let full = 0.6 * Double(255 - ground)
        var ink = 0.0
        for y in stride(from: top + 12, to: top + 32, by: 1) {
            for x in stride(from: m.spine + 385, to: m.spine + 430, by: 1) {
                let c = shots.rgb(b, x, y)
                ink += Double(max(0, min(c.r, c.g, c.b) - ground)) / full
            }
        }
        return ink
    }

    /// D. The mock's playing row is bold, its time too (`font-weight: 700`, inherited); the other
    /// rows' numbers and times are medium (500, inherited).
    @Test func thePlayingRowsTimeIsBold() throws {
        let plain = try shots.render(InnerSleeveSnapshotTests.opened(), place: 4, fold: 1, "open")
        var s = InnerSleeveSnapshotTests.opened()
        _ = reduce(&s, .songTap(row: 3), InnerSleeveSnapshotTests.at(104))
        s.isPlaying = true
        let lit = try shots.render(s, place: 4, fold: 1, "open-playing")
        let bold = timeInk(lit, row: 3), medium = timeInk(plain, row: 3)
        print("Inner playing time ink: \(bold) over \(medium)")
        #expect(bold > medium * 1.12, "the playing row's time is not bold: ink \(bold) over \(medium)")
    }

    /// The open album with the many-coloured cover (the cover only; its page colour is not judged yet).
    @Test func theOpenAlbumWithAManyColouredCover() throws {
        let colorful = try #require(InnerAlbumScreenSnapshotTests.colorfulCover())
        let art = Artwork { $0 == "c4" ? colorful : PocketSnapshotTests.flatCover($0) }
        let shot = try shots.render(InnerSleeveSnapshotTests.opened(), place: 4, art: art, fold: 1, "open-colorful")
        // The cover's top left block (red) on the left page's top left.
        let red = shots.rgb(shot, m.pagesLeft + 60, m.pagesTop + 60)
        #expect(red.r > red.g + 80, "no many-coloured cover on the left page: \(red)")
    }

    /// A film of the open (and, played back, the close): the fold in steps of 0.1.
    @Test func aFilmOfTheAlbumOpening() throws {
        let s = InnerSleeveSnapshotTests.opened()
        for step in 0...10 {
            _ = try shots.render(s, place: 4, fold: Double(step) / 10, "film-\(step < 10 ? "0" : "")\(step)")
        }
    }
}
