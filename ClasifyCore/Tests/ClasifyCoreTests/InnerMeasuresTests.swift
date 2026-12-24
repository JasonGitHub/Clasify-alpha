import Foundation
import Testing
@testable import ClasifyCore

/// #1184: the album screen's sizes on the Duo's inner display and on an iPhone on its side.
struct InnerMeasuresTests {
    func close(_ a: Double, _ b: Double, _ what: String = "", within: Double = 1e-9) {
        #expect(abs(a - b) < within, "\(what): \(a) vs \(b)")
    }

    @Test func theDuoNumbersAreTodays() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theDuoNumbersAreTodays") }

        let d = InnerMeasures.duo
        #expect(d.width == 951 && d.height == 669 && d.side == 340 && d.top == 92 && d.center == 475.5)
        #expect(d.titleGap == 30 && d.titleLine == 33 && d.subtitleGap == 7)
        #expect(d.first == 250 && d.step == 44 && d.depth == 180 && d.deeper == 22 && d.seen == 6)
        #expect(d.dim == 0.1 && d.darkCap == 0.44 && d.fade == nil)
        // The strip's own constants (Builder 1's code reads these) are the Duo's.
        #expect(InnerStripPose.side == d.side && InnerStripPose.top == d.top && InnerStripPose.center == d.center)
        #expect(InnerStripPose.first == d.first && InnerStripPose.step == d.step && InnerStripPose.seen == d.seen)
        #expect(InnerStripPose.depth == d.depth && InnerStripPose.deeper == d.deeper)
        // InnerStripPhysics (#1179): 165 points a cover, 400 a fold.
        #expect(d.pointsPerCover == 165 && d.pointsPerFold == 400)
        // #1255 (BUILD OK 00:24 JST 12-24, duo/line-bar spec): the bar with the progress line,
        // 600 x 64 at x 175.5, y 572, radius 20, its cover 44: centered, as wide as the side bar.
        #expect(d.barWidth == 600 && d.barHeight == 64 && d.barLeft == 175.5 && d.barTop == 572 && d.barRadius == 20)
        #expect(d.barLeft + d.barWidth / 2 == d.center)
        #expect(d.barCover == 44)
        // Song line x +66, y +12, 366 wide; progress row x +66, y +36, 366 wide.
        #expect(d.barWordsLeft == 66 && d.barSongTop == 12 && d.barSongWidth == 366)
        #expect(d.barRowTop == 36 && d.barRowWidth == 366)
    }

    @Test func theSideNumbersAreTheSpecs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSideNumbersAreTheSpecs") }

        let s = InnerMeasures.side
        #expect(s.width == 956 && s.height == 440 && s.side == 236 && s.top == 28 && s.center == 478)
        #expect(s.titleSize == 23 && s.titleLine == 28 && s.artistSize == 15 && s.artistLine == 20)
        #expect(s.titleGap == 17 && s.subtitleGap == 3)
        #expect(s.first == 176 && s.step == 38 && s.depth == 125 && s.deeper == 15 && s.seen == 8)
        #expect(s.dim == 0.06 && s.darkCap == 0.5 && s.fade == .init(clear: 0.065, full: 0.14))
        // Two equal squares (BUILD OK 15:54 JST 12-23): cover 178 to 478, song page 478 to 778, the
        // spine in the middle of the screen.
        #expect(s.pageSide == 300 && s.songPage == 300 && s.pagesLeft == 178 && s.pagesTop == 26 && s.spine == 478)
        #expect(s.pagesLeft + s.pageSide == s.spine && s.spine + s.songPage == 778 && s.spine == s.center)
        #expect(s.row == 44 && s.rowText == 15)
        // Sideways spec, "Bottom bar with a progress line": "600 x 56, x 178, y 354, radius 18: as
        // wide as the open album"; "Cover | 38".
        #expect(s.barWidth == 600 && s.barHeight == 56 && s.barLeft == 178 && s.barTop == 354 && s.barRadius == 18)
        #expect(s.barCover == 38)
        // Line x 238, 372 wide, y 362; progress row x 238, 374 wide, y 386.
        #expect(s.barLeft + s.barWordsLeft == 238 && s.barTop + s.barSongTop == 362 && s.barSongWidth == 372)
        #expect(s.barTop + s.barRowTop == 386 && s.barRowWidth == 374)
        #expect(s.pointsPerCover == 120 && s.pointsPerFold == 400)  // mock `PXC: 120`, `FOLD = 400`
    }

    @Test func bothBarsKeepTheirWordsAndKeysInside() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) bothBarsKeepTheirWordsAndKeysInside") }

        // #1255: one bar form on both. The song line and the row end 14 before the keys (3 x 44,
        // 4 before each, 10 from the right), the row on the side 2 later (spec 374).
        for m in [InnerMeasures.duo, .side] {
            let keys = m.barWidth - 10 - 3 * 48
            #expect(m.barWordsLeft + m.barSongWidth + 14 == keys, "\(m.width): song line \(m.barWordsLeft + m.barSongWidth)")
            #expect(m.barWordsLeft + m.barRowWidth <= keys - 12, "\(m.width): progress row")
            #expect(m.barRowTop + 16 <= m.barHeight - 8 && m.barSongTop + 20 <= m.barRowTop + 4)
        }
    }

    @Test func theDefaultPoseIsTheDuos() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theDefaultPoseIsTheDuos") }

        // Every pose with no measures given equals the `.duo` one: Builder 1's tests and pictures stay.
        for place in stride(from: -0.3, through: 8.3, by: 0.1) {
            for open in [0, 0.3, 1.0] {
                for i in 0..<9 {
                    #expect(InnerStripPose.cover(i, place: place, open: open) == InnerStripPose.cover(i, place: place, open: open, in: .duo))
                }
            }
        }
    }

    @Test func theSideStripFollowsTheSpec() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSideStripFollowsTheSpec") }

        let s = InnerMeasures.side
        let first = try #require(InnerStripPose.cover(6, place: 5, in: s))
        close(first.x, 176); close(first.back, 125); close(first.angle, -65); close(first.dark, 0.2)
        let third = try #require(InnerStripPose.cover(8, place: 5, in: s))
        close(third.x, 176 + 2 * 38); close(third.back, 125 + 2 * 15); close(third.dark, 0.2 + 2 * 0.06)
        let far = try #require(InnerStripPose.cover(13, place: 5, in: s))
        close(far.dark, 0.2 + 0.42)  // .06 x 7, under the cap .5
        #expect(InnerStripPose.cover(14, place: 5, in: s) == nil)  // seen 8
        #expect(InnerStripPose.covers(count: 30, place: 10, in: s).count == 17)
    }

    @Test func theWindowPicksTheMeasures() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWindowPicksTheMeasures") }

        let duo = InnerLayout(width: 951, height: 669)
        #expect(duo.measures == .duo && duo.scale == 1 && duo.shownWidth == 951)
        let max = InnerLayout(width: 956, height: 440)
        #expect(max.measures == .side && max.scale == 1 && max.shownWidth == 956)
        let seventeen = InnerLayout(width: 874, height: 402)
        #expect(seventeen.measures == .side); close(seventeen.scale, 402.0 / 440)
        close(seventeen.shownWidth, 874 / (402.0 / 440))
        let se = InnerLayout(width: 667, height: 375)
        close(se.scale, 375.0 / 440); close(se.shownWidth, 667 / (375.0 / 440))
        // The album fits on the SE: 91 design points free on each side of the two squares.
        close((se.shownWidth - (778 - 178)) / 2, 91, within: 1)
    }

    @Test func theFadeIsFromTheWindowsOwnWidth() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFadeIsFromTheWindowsOwnWidth") }

        let max = InnerLayout(width: 956, height: 440)
        close(max.fade(atX: 478 - 478), 0)  // at the left edge
        close(max.fade(atX: 0.065 * 956), 0)
        close(max.fade(atX: 0.14 * 956), 1)
        close(max.fade(atX: 478), 1)
        close(max.fade(atX: 956 - 0.065 * 956), 0)  // the right side the same
        let se = InnerLayout(width: 667, height: 375)
        let left = 478 - se.shownWidth / 2
        close(se.fade(atX: left + 0.065 * se.shownWidth), 0)
        close(se.fade(atX: left + 0.14 * se.shownWidth), 1)
        #expect(InnerLayout(width: 951, height: 669).fade(atX: 0) == 1)  // no fade on the Duo
    }

    @Test func theSEDrawsFewerSideCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSEDrawsFewerSideCovers") }

        let count = 40, place = 20.0
        let max = InnerLayout(width: 956, height: 440).covers(count: count, place: place)
        let seventeen = InnerLayout(width: 874, height: 402).covers(count: count, place: place)
        let se = InnerLayout(width: 667, height: 375).covers(count: count, place: place)
        #expect(se.count < max.count && seventeen.count <= max.count)
        #expect(se.contains { $0.index == 20 } && se.contains { $0.index == 19 } && se.contains { $0.index == 21 })
        // The same on both sides: the camera may be left or right.
        let l = se.filter { $0.index < 20 }.count, r = se.filter { $0.index > 20 }.count
        #expect(l == r)
        // The Duo has no fade: its strip is the pose's.
        #expect(InnerLayout(width: 951, height: 669).covers(count: count, place: place).map(\.index)
            == InnerStripPose.covers(count: count, place: place).map(\.index))
    }

    @Test func theFingerMovesTheSameShareAtEverySize() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFingerMovesTheSameShareAtEverySize") }

        // A finger over one first-cover distance in window points moves the strip by the same share
        // on each phone; the scale is taken out first.
        let max = InnerLayout(width: 956, height: 440), se = InnerLayout(width: 667, height: 375)
        close(max.covers(forFinger: 120), 1)
        close(se.covers(forFinger: 120 * se.scale), 1)
        close(se.fold(forFinger: 400 * se.scale), 1)
        close(InnerLayout(width: 951, height: 669).covers(forFinger: 165), 1)
        close(InnerLayout(width: 951, height: 669).fold(forFinger: 400), 1)
    }

    @Test func touchAreasStay44() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) touchAreasStay44") }

        let se = InnerLayout(width: 667, height: 375)
        close(se.measures.row * se.scale, 37.5)  // drawn 37 high (spec)
        #expect(se.touch(se.measures.row) == 44)
        #expect(InnerLayout(width: 956, height: 440).touch(44) == 44)
        #expect(InnerLayout(width: 956, height: 440).touch(56) == 56)
    }

    @Test func nothingTouchableSitsInTheSideInsets() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nothingTouchableSitsInTheSideInsets") }

        // 17 Pro Max on its side: 62 pt for the camera on one side, 21 pt for the home bar below
        // (sim/insets.md). The layout is symmetric, so camera left and right are the same.
        let s = InnerMeasures.side, inset = 62.0, home = 21.0
        #expect(s.pagesLeft > inset && s.barLeft > inset)
        #expect(s.pagesLeft + s.pageSide + s.songPage < s.width - inset && s.barLeft + s.barWidth < s.width - inset)
        #expect(s.barTop + s.barHeight < s.height - home)
        // The pages and the bar are centered, so camera left and camera right give the same picture.
        #expect((s.pagesLeft + s.pagesLeft + s.pageSide + s.songPage) / 2 == s.center)
        #expect(s.barLeft + s.barWidth / 2 == s.center && s.center == s.width / 2)
    }
}
