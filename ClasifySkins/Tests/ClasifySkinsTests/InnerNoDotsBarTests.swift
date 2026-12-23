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

    @Test func theDuoBarsLongLineFadesAtItsEnd() throws {
        let b = try bar.render(Self.long(), "no-dots-duo-long", time: 0)
        expectFaded(b, end: Self.duoEnd, top: Self.duoTitleTop + 3, height: 14, "Duo bar line")
    }

    @Test func theDuoBarsLongLineScrollsWithNowPlayingsTiming() throws {
        let rest = try bar.render(Self.long(), "no-dots-duo-long-rest", time: 0)
        let moving = try bar.render(Self.long(), "no-dots-duo-long-moving", time: 1.5 + 4)  // 112 points on
        var differ = 0
        for y in stride(from: Self.duoTitleTop + 2, to: Self.duoTitleTop + 18, by: 1) {
            for x in stride(from: Self.duoWords, to: Self.duoEnd - 22, by: 1)
            where abs(bar.gray(bar.rgb(rest, x, y)) - bar.gray(bar.rgb(moving, x, y))) > 60 { differ += 1 }
        }
        #expect(differ > 300, "the Duo bar's long line does not move: \(differ)")
    }

    @Test func aLongMessageInTheDuoBarFadesAtItsEnd() throws {
        let b = try bar.render(Self.toast(Self.long()), "no-dots-duo-message")
        expectFaded(b, end: Self.duoEnd, top: Self.duoMid - 7, height: 14, "Duo bar message")
    }

    @Test func aLongMessageInTheBarOnItsSideFadesAtItsEnd() throws {
        let b = try bar.render(Self.toast(Self.long()), size: Self.side, "no-dots-side-message")
        expectFaded(b, end: Self.sideEnd, top: Self.sideMid - 7, height: 14, "side bar message")
    }

    @Test(arguments: [false, true]) func withReduceMotionTheLongLineRestsAtTheLeftWithTheFade(side: Bool) throws {
        // Reduce Motion on (the override, as the system's): at 5.5 s, when the line would be 112
        // points on, it is drawn as at rest, from the left, and its end still fades.
        let size = side ? Self.side : InnerAlbumScreenSnapshotTests.duo, name = side ? "side" : "duo"
        let words = side ? Self.sideWords : Self.duoWords, end = side ? Self.sideEnd : Self.duoEnd
        let top = side ? 362.0 : Self.duoTitleTop
        let rest = try bar.render(Self.long(), size: size, "no-dots-\(name)-long-rest", time: 0)
        let still = try bar.render(Self.long(), size: size, "no-dots-\(name)-reduce-motion", time: 5.5, reduceMotion: true)
        var differ = 0
        for y in stride(from: top + 2, to: top + 18, by: 1) {
            for x in stride(from: words, to: end, by: 1)
            where abs(bar.gray(bar.rgb(rest, x, y)) - bar.gray(bar.rgb(still, x, y))) > 60 { differ += 1 }
        }
        #expect(differ < 20, "\(name): Reduce Motion, the line moved: \(differ)")
        expectFaded(still, end: end, top: top + 3, height: 14, lit: 130, "\(name) bar line, Reduce Motion")
    }

    @Test func theBarsSourceHasNoTailTruncation() throws {
        // #1252: no `.truncationMode(.tail)` and no "…" in the bar files.
        let pocket = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/ClasifySkins/Pocket")
        for name in ["InnerBar.swift", "InnerLineBar.swift"] {
            let text = try String(contentsOf: pocket.appendingPathComponent(name), encoding: .utf8)
            #expect(!text.contains(".truncationMode(.tail)"), "\(name) still truncates with \"…\"")
            #expect(!text.contains("\u{2026}"), "\(name) holds a \"…\"")
        }
    }
}
