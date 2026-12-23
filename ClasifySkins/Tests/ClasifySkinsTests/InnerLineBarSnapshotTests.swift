import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The bottom bar with a progress line on a phone on its side (sideways spec, "Bottom bar with a
/// progress line"; Jason's BUILD OK 15:54 JST 12-23). Numbers are the spec's, in design points of
/// the 956 x 440 layout. MATCH pictures go to `SNAPSHOT_DIR/duo-inner-bar/side-line-*` at 1x and 3x.
@Suite @MainActor struct InnerLineBarSnapshotTests {
    let bar = InnerBarSnapshotTests()
    var shots: InnerAlbumScreenSnapshotTests { bar.shots }
    static let size = InnerAlbumScreenSnapshotTests.side, se = CGSize(width: 667, height: 375)
    // Spec: bar 600 x 56 at x 178, y 354; cover 38 at x 188; line x 238, 372 wide, y 362, 20 high;
    // progress row x 238, 374 wide, y 386, 16 high; keys 44 at x 628, 676, 724, y 360.
    static let mid = 382.0, cover = 188.0 + 19, words = 238.0, lineEnd = 610.0
    static let rowMid = 394.0, rowLeft = 238.0, rowRight = 612.0
    static let keys = [650.0, 698, 746]

    /// The line's ends: after the time played and 8, to 8 before the time left.
    func line(_ played: String, _ left: String) -> (from: Double, to: Double) {
        let p = InnerSongLine.textWidth(played, size: 12, weight: .medium), l = InnerSongLine.textWidth(left, size: 12, weight: .medium)
        return (Self.rowLeft + p + 8, Self.rowRight - l - 8)
    }

    func gray(_ b: NSBitmapImageRep, _ x: Double, _ y: Double) -> Int { bar.gray(bar.rgb(b, x, y)) }

    @Test func theTimesAlwaysAddUpToTheSongsLength() {
        var s = InnerBarSnapshotTests.screen(t: 50.7, playing: true)
        s.library[0].tracks[4].duration = 185.4
        let ref = InnerBarSnapshotTests.song
        let at = InnerProgressRow.times(s, ref)
        #expect(at.played == "0:50" && at.left == "-2:15", "\(at)")
        func seconds(_ text: String) -> Int {
            let p = text.trimmingCharacters(in: ["-"]).split(separator: ":").compactMap { Int($0) }
            return p[0] * 60 + p[1]
        }
        for t in stride(from: 0.0, through: 185.4, by: 0.37) {
            s.t = t
            let x = InnerProgressRow.times(s, ref)
            #expect(seconds(x.played) + seconds(x.left) == 185, "at \(t): \(x.played) \(x.left)")
        }
        s.current = nil  // nothing played yet: 0:00, an empty line, the whole length left
        let none = InnerProgressRow.times(s, ref)
        #expect(none.played == "0:00" && none.left == "-3:05" && none.fraction == 0)
    }

    @Test func aLongLineWaitsScrollsOnceAndRestsAsOnNowPlaying() {
        let w = 500.0
        #expect(InnerSongLine.shift(width: w, room: 372, at: 1.4) == 0)  // wait 1.5 s
        #expect(abs(InnerSongLine.shift(width: w, room: 372, at: 1.5 + 4) - 4 * 28) < 1e-9)  // 28 points a second
        let scroll = (w + 28) / 28
        #expect(InnerSongLine.shift(width: w, room: 372, at: 1.5 + scroll + 4) == 0)  // the 8 s rest, at the start
        #expect(abs(InnerSongLine.shift(width: w, room: 372, at: 1.5 + scroll + 8 + 1.5 + 1) - 28) < 1e-9)  // again
        #expect(InnerSongLine.shift(width: 300, room: 372, at: 5) == 0)  // fits: no move
    }

    @Test func theSideBarIsAsWideAsTheOpenAlbumWithOneLineAndTheProgressRow() throws {
        let s = InnerBarSnapshotTests.screen(t: 50, playing: true)  // "Song Five", "Artist Four", 100 s
        let shot = try bar.render(s, size: Self.size, "side-line-playing")
        _ = try bar.render(s, size: Self.size, scale: 1, "side-line-playing")
        // The glass from x 178 to 778.
        #expect(gray(shot, 181, Self.mid) > gray(shot, 175, Self.mid) + 4, "the bar does not start at 178")
        #expect(gray(shot, 775, Self.mid) > gray(shot, 781, Self.mid) + 4, "the bar does not end at 778")
        // The cover, 38.
        let c4 = try bar.flatRaw("c4")
        #expect(shots.near(bar.rgb(shot, Self.cover, Self.mid), c4), "the bar's cover")
        #expect(!shots.near(bar.rgb(shot, 188 + 38 + 3, Self.mid), c4, 30), "the cover is wider than 38")
        // Song (white) then artist (66 %) on one line, y 362 to 382.
        let song = InnerSongLine.textWidth("Song Five", size: 15, weight: .semibold)
        #expect(bar.brightest(shot, x: Self.words, y: 364, w: song, h: 16) > 200, "no song")
        let artist = bar.brightest(shot, x: Self.words + song + 8 + 1, y: 366, w: 50, h: 13)
        #expect(artist > 120 && artist < 215, "the artist is not beside the song at 66 %: \(artist)")
        // The progress row: "0:50", the line half played, "-0:50".
        #expect(bar.brightest(shot, x: Self.rowLeft, y: 388, w: 20, h: 12) > 120, "no time played")
        #expect(bar.brightest(shot, x: Self.rowRight - 22, y: 388, w: 20, h: 12) > 120, "no time left")
        let l = line("0:50", "-0:50"), len = l.to - l.from
        #expect(gray(shot, l.from + 0.25 * len, Self.rowMid) > 200, "the played part is not white")
        #expect(gray(shot, l.from + 0.75 * len, Self.rowMid) < 150, "the part to play is lit")
        #expect(gray(shot, l.from + 0.75 * len, Self.rowMid - 4) < gray(shot, l.from + 0.75 * len, Self.rowMid) - 4,
                 "the line is more than 4 high")
        // The keys: pause mark 25 (its left bar at 691 to 696), no ring.
        #expect(bar.brightest(shot, x: 692, y: 376, w: 3, h: 12) > 200, "no pause mark")
        #expect(gray(shot, Self.keys[1], Self.mid) < 150, "the pause mark's middle is lit")
        #expect(gray(shot, Self.keys[1] + 20, Self.mid) < 150, "a ring around Play")
        #expect(bar.brightest(shot, x: Self.keys[0] - 8, y: Self.mid - 4, w: 16, h: 8) > 200, "no previous key")
        #expect(bar.brightest(shot, x: Self.keys[2] - 8, y: Self.mid - 4, w: 16, h: 8) > 200, "no next key")
    }

    @Test func nothingPlayedShowsZeroAnEmptyLineAndTheWholeLength() throws {
        let s = InnerBarSnapshotTests.screen()
        let shot = try bar.render(s, size: Self.size, "side-line-nothing-played")
        _ = try bar.render(s, size: Self.size, scale: 1, "side-line-nothing-played")
        let l = line("0:00", "-1:40")
        #expect(gray(shot, l.from + 3, Self.rowMid) < 150, "the line is not empty")
        #expect(bar.brightest(shot, x: Self.rowRight - 26, y: 388, w: 24, h: 12) > 120, "no time left")
        #expect(gray(shot, Self.keys[1], Self.mid) > 200, "no play mark")
    }

    @Test func aMessageTakesTheLineAndTheRowInTheMiddleOfTheBar() throws {
        var s = InnerBarSnapshotTests.screen(t: 50, playing: true)
        s.toast = "Offline Mode On"; s.toastUntil = 200
        let shot = try bar.render(s, size: Self.size, "side-line-message")
        _ = try bar.render(s, size: Self.size, scale: 1, "side-line-message")
        #expect(bar.brightest(shot, x: Self.words, y: Self.mid - 6, w: 100, h: 12) > 200, "no message")
        #expect(bar.brightest(shot, x: Self.rowLeft, y: 394, w: 40, h: 6) < 110, "the time played still shows")
        #expect(bar.brightest(shot, x: Self.rowRight - 40, y: 394, w: 40, h: 6) < 110, "the time left still shows")
        #expect(bar.brightest(shot, x: 450, y: 392, w: 100, h: 4) < 110, "the line still shows")
        #expect(bar.brightest(shot, x: 692, y: 376, w: 3, h: 12) > 200, "the keys went")
    }

    @Test func aLongNameFadesAtItsEndAndScrollsAsOneLine() throws {
        var s = InnerBarSnapshotTests.screen(t: 31, playing: true)
        s.library[0].tracks[4].title = "A Very Long Song Name That Runs On Past The Bar"  // no real names in pictures
        s.library[0].tracks[4].artist = "The Long Name Band"
        let width = InnerSongLine.width(title: s.library[0].tracks[4].title, artist: "The Long Name Band")
        #expect(width > InnerMeasures.side.barSongWidth, "the test line fits: \(width)")
        let rest = try bar.render(s, size: Self.size, "side-line-long", time: 0)
        _ = try bar.render(s, size: Self.size, scale: 1, "side-line-long", time: 0)
        // No "...": the last 22 points fade out, and nothing shows past 610.
        #expect(bar.brightest(rest, x: Self.lineEnd - 3, y: 364, w: 3, h: 16) < 150, "the end does not fade")
        #expect(bar.brightest(rest, x: Self.lineEnd + 2, y: 364, w: 12, h: 16) < 110, "the line runs past 610")
        // In the move: at 5.5 s it has moved 112 points; the words differ from the rest's.
        let moving = try bar.render(s, size: Self.size, "side-line-long-moving", time: 5.5)
        _ = try bar.render(s, size: Self.size, scale: 1, "side-line-long-moving", time: 5.5)
        var differ = 0
        for y in stride(from: 364.0, to: 380, by: 1) {
            for x in stride(from: Self.words, to: Self.lineEnd - 22, by: 1) where abs(gray(rest, x, y) - gray(moving, x, y)) > 60 { differ += 1 }
        }
        #expect(differ > 300, "the long line does not move: \(differ)")
    }

    @Test func theOpenAlbumLoadingAndTheSEHaveTheSameBar() throws {
        var open = InnerSleeveSnapshotTests.opened()
        open.current = InnerBarSnapshotTests.song; open.t = 40; open.isPlaying = true
        let shot = try bar.render(open, size: Self.size, fold: 1, "side-line-open")
        _ = try bar.render(open, size: Self.size, scale: 1, fold: 1, "side-line-open")
        #expect(bar.brightest(shot, x: 692, y: 376, w: 3, h: 12) > 200, "no bar under the open album")
        var loading = InnerStatesTests.loading()
        loading.current = InnerBarSnapshotTests.song; loading.t = 20
        try bar.render(loading, size: Self.size, "side-line-loading")
        // iPhone SE: the same bar, scaled by 375 / 440.
        let k = 375.0 / 440, left = (667 / k - 956) / 2  // the design is centered
        let se = try bar.render(InnerBarSnapshotTests.screen(t: 50, playing: true), size: Self.se, "side-line-se")
        try bar.render(open, size: Self.se, fold: 1, "side-line-se-open")
        let x = (Self.keys[1] - 6 + left) * k, y = (Self.mid - 6) * k
        let pause = bar.brightest(se, x: x - 1, y: y, w: 3, h: 12 * k)
        #expect(pause > 200, "SE: no pause mark at the scaled place: \(pause)")
    }
}
