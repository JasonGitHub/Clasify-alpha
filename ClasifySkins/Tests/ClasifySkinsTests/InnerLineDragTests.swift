import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1256 (Jason's BUILD OK 00:31 JST 12-24, spec design-review/iphone-cx/sideways/drag-line.md):
/// dragging the bar's progress line, on a phone on its side and on the Duo. MATCH pictures:
/// `SNAPSHOT_DIR/duo-inner-bar/drag-*` (rest, held, after the lift, paused; side and Duo).
@Suite @MainActor struct InnerLineDragSkinTests {
    let bar = InnerBarSnapshotTests()
    static let side = InnerAlbumScreenSnapshotTests.side, duo = InnerAlbumScreenSnapshotTests.duo

    // MARK: the finger (CTO point a: nothing before 4 pt; a lift under 4 pt is the tap)

    @Test func underFourPointsNothingIsSentAndTheLiftIsTheTap() {
        var f = InnerLineFinger(lineWidth: 300)
        #expect(f.move(dx: 2, dy: 2) == nil && f.move(dx: -3.9, dy: 0) == nil)
        #expect(f.lift == .barSongTap && f.cancel == nil)
    }

    @Test func pastFourPointsEachMoveSendsTheFingersShareOfTheLine() {
        var f = InnerLineFinger(lineWidth: 300)
        #expect(f.move(dx: 4, dy: 0) == .lineDrag(fraction: 4.0 / 300))
        #expect(f.move(dx: 1, dy: 0) == .lineDrag(fraction: 1.0 / 300))  // once moving, every move counts
        #expect(f.move(dx: -150, dy: 9) == .lineDrag(fraction: -0.5))  // only the side travel moves the place
        #expect(f.lift == .lineLift && f.cancel == .lineCancel)
    }

    @Test func theLineAreaIsTheBarsForThePageSwipe() {
        // The area reaches below the bar: a touch there must not close the open album.
        for m in [InnerMeasures.side, InnerMeasures.duo] {
            let a = m.lineTouch
            let below = CGPoint(x: a.left + a.width / 2, y: a.top + a.height - 1)
            #expect(below.y > m.barTop + m.barHeight)
            var swipe = InnerPageSwipe(start: 1, at: below, in: m)
            #expect(swipe.onBar && swipe.move(dx: -60, dy: 0) == nil && swipe.lift(speed: -500) == nil)
            #expect(InnerStripFinger(at: below, in: m) == nil)  // nor move the covers
        }
    }

    @Test func theLineWidthIsTheRowLessTheTimes() {
        let s = InnerBarSnapshotTests.screen(t: 50, playing: true)
        for m in [InnerMeasures.side, InnerMeasures.duo] {
            let w = InnerProgressRow.lineWidth(s, InnerBarSnapshotTests.song, measures: m)
            #expect(w > m.barRowWidth - 100 && w < m.barRowWidth - 16, "\(w)")
        }
    }

    // MARK: the look

    static func dragged(_ s: AppState, _ fraction: Double) -> AppState {
        var s = s
        _ = reduce(&s, .lineDrag(fraction: fraction), InnerBarSnapshotTests.at(200))
        return s
    }

    /// The row's middle in the window's design points, and its left and right.
    static func row(_ m: InnerMeasures) -> (mid: Double, left: Double, right: Double) {
        let left = m.barLeft + m.barWordsLeft, mid = m.barTop + m.barRowTop + 8
        return (mid, left, left + m.barRowWidth)
    }

    func gray(_ b: NSBitmapImageRep, _ x: Double, _ y: Double) -> Int { bar.gray(bar.rgb(b, x, y)) }

    @Test func heldTheLineIsEightHighTheTimesWhiteAndBothFollowTheFinger() throws {
        for (size, name) in [(Self.side, "side"), (Self.duo, "duo")] {
            let m = InnerLayout(width: size.width, height: size.height).measures, r = Self.row(m)
            let rest = InnerBarSnapshotTests.screen(t: 20, playing: true)
            let held = Self.dragged(rest, 0.5)  // 20 s + half the song: 70 s
            #expect(InnerProgressRow.times(held, InnerBarSnapshotTests.song).played == "1:10")
            let a = try bar.render(rest, size: size, "drag-\(name)-rest", reduceMotion: true)
            let b = try bar.render(held, size: size, "drag-\(name)-held", reduceMotion: true)
            var lifted = held
            _ = reduce(&lifted, .lineLift, InnerBarSnapshotTests.at(200.2))
            _ = try bar.render(lifted, size: size, "drag-\(name)-after-lift", reduceMotion: true)
            #expect(lifted.t == 70 && lifted.innerLineShown == nil)
            // The line, at a third of its length: played in both (20 s and 70 s of 100).
            let width = InnerProgressRow.lineWidth(held, InnerBarSnapshotTests.song, measures: m)
            let x = r.right - (r.right - r.left - width) / 2 - width * 0.85  // about 15 % into the line
            #expect(gray(a, x, r.mid) > 200 && gray(b, x, r.mid) > 200, "\(name): the played part")
            #expect(gray(a, x, r.mid - 3) < 150, "\(name): at rest the line is more than 4 high")
            #expect(gray(b, x, r.mid - 3) > 200, "\(name): held, the line is not 8 high")
            // Held, the line follows the finger: lit at 60 % of the row, dark there at rest.
            let mid = r.left + (r.right - r.left) * 0.6
            #expect(gray(a, mid, r.mid) < 150 && gray(b, mid, r.mid) > 200, "\(name): the line does not follow")
            // Held, the times are white.
            let restTime = bar.brightest(a, x: r.left, y: r.mid - 6, w: 22, h: 12)
            let heldTime = bar.brightest(b, x: r.left, y: r.mid - 6, w: 22, h: 12)
            #expect(restTime < 215 && heldTime > 235, "\(name): times \(restTime) -> \(heldTime)")
        }
    }

    @Test func pausedTheDragMovesThePlaceAndStaysPaused() throws {
        let paused = InnerBarSnapshotTests.screen(t: 20, playing: false)
        var s = Self.dragged(paused, 0.3)
        _ = try bar.render(s, size: Self.side, "drag-side-paused-held", reduceMotion: true)
        let fx = reduce(&s, .lineLift, InnerBarSnapshotTests.at(200.2))
        _ = try bar.render(s, size: Self.side, "drag-side-paused-after-lift", reduceMotion: true)
        #expect(s.t == 50 && !s.isPlaying)
        #expect(fx.contains { if case .seek(50, _) = $0 { true } else { false } })
    }
}
