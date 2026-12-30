import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1252 (P3, Jason on build 177: "we have a no ... policy"): the album screen's bars never draw
/// "…". A text wider than its room stays on one line from the left, cut at the room's right edge,
/// and its last 22 points fade out (spec `sideways/no-dots-header/spec.md`, part 1). Since #1255
/// the Duo bar has the one line of the side bar: song and artist scroll together. Pictures for the MATCH go to
/// `SNAPSHOT_DIR/duo-inner-bar/no-dots-*` at 3x.
@Suite @MainActor struct InnerNoDotsBarTests {
    let bar = InnerBarSnapshotTests()
    static let longTitle = "A Very Long Song Name That Runs On Past The Bar"  // made up: no real names in pictures
    static let longArtist = "The Long Name Band With A Very Long Name Too"
    static let longToast = "This is a long message that does not fit in the bar at all"

    // The Duo bar (600 x 64 at x 175.5, y 572): the line starts at 175.5 + 66, 366 wide, y + 12.
    static let duo = InnerMeasures.duo
    static let duoWords = duo.barLeft + 66, duoEnd = duoWords + 366
    static let duoTitleTop = duo.barTop + 12, duoMid = duo.barTop + 32
    // The bar on its side: words x 238 to 610, the bar's middle at y 382.
    static let side = CGSize(width: 956, height: 440), sideWords = 238.0, sideEnd = 610.0, sideMid = 382.0

    static func long(t: Double = 31) -> AppState {
        var s = InnerBarSnapshotTests.screen(t: t, playing: true)
        s.library[0].tracks[4].title = longTitle
        s.library[0].tracks[4].artist = longArtist
        return s
    }

    static func toast(_ s: AppState) -> AppState {
        var s = s
        s.toast = longToast; s.toastUntil = 200
        return s
    }

    /// A long line is cut, not shortened with "…": the words reach into the fade (bright just
    /// before it starts) and the last 3 points before the room's edge are faded out. With "…" the
    /// words stop early and the last dot sits at the edge.
    func expectFaded(_ b: NSBitmapImageRep, end: Double, top: Double, height: Double, lit: Int = 190, _ what: String) {
        let before = bar.brightest(b, x: end - 40, y: top, w: 14, h: height)
        let edge = bar.brightest(b, x: end - 3, y: top, w: 3, h: height)
        #expect(before > lit, "\(what): the words do not reach the fade (\(before))")
        #expect(edge < 150, "\(what): the edge is not faded, a \"…\"? (\(edge))")
    }






}
