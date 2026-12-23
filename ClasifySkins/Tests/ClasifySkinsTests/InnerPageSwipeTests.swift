import ClasifyCore
import CoreGraphics
import Testing

@testable import ClasifySkins

/// The finger on the open album, as the mock's `page` (flow.js): a swipe to the left folds the
/// page back, 400 points for the whole fold; an upright move on the page is the list's scroll;
/// a tap beside the page closes.
struct InnerPageSwipeTests {
    let m = InnerMeasures.duo
    var onPage: CGPoint { CGPoint(x: m.spine + 200, y: m.pagesTop + 200) }
    var beside: CGPoint { CGPoint(x: 10, y: 20) }

    @Test func aSwipeToTheLeftFoldsThePageUnderTheFinger() {
        var swipe = InnerPageSwipe(start: 1, at: onPage, in: m)
        #expect(swipe.move(dx: -5, dy: 1) == nil)  // not yet a swipe
        #expect(swipe.move(dx: -10, dy: 1) == 1)  // a swipe from here on
        #expect(swipe.move(dx: -210, dy: 3) == 0.5)
        #expect(swipe.move(dx: -900, dy: 3) == 0)
        #expect(swipe.move(dx: 200, dy: 3) == 1)  // back right: open again, no further
        #expect(swipe.lift(speed: -800) == .pageLift(velocity: -2))
    }

    @Test func anUprightMoveOnThePageIsTheListsScroll() {
        var swipe = InnerPageSwipe(start: 1, at: onPage, in: m)
        #expect(swipe.move(dx: -3, dy: 20) == nil)
        #expect(swipe.move(dx: -100, dy: 20) == nil)  // the list has it
        #expect(swipe.lift(speed: -800) == nil)
    }

    @Test func aSwipeToTheRightDoesNothing() {
        var swipe = InnerPageSwipe(start: 1, at: onPage, in: m)
        #expect(swipe.move(dx: 60, dy: 0) == nil)
        #expect(swipe.lift(speed: 300) == nil)
    }

    @Test func aTapBesideThePageClosesTheAlbum() {
        let tap = InnerPageSwipe(start: 1, at: beside, in: m)
        #expect(tap.lift(speed: 0) == .albumClose)
        // On the cover (left page) too: it is beside the song page.
        let cover = InnerPageSwipe(start: 1, at: CGPoint(x: m.pagesLeft + 100, y: m.pagesTop + 100), in: m)
        #expect(cover.lift(speed: 0) == .albumClose)
        // A tap on the page itself is the row's.
        #expect(InnerPageSwipe(start: 1, at: onPage, in: m).lift(speed: 0) == nil)
        // The bottom bar keeps its own taps.
        let bar = CGPoint(x: m.barLeft + 20, y: m.barTop + 20)
        #expect(InnerPageSwipe(start: 1, at: bar, in: m).lift(speed: 0) == nil)
    }

    @Test func aSwipeBesideThePageFoldsItToo() {
        var swipe = InnerPageSwipe(start: 1, at: beside, in: m)
        #expect(swipe.move(dx: 0, dy: 30) == nil)  // upright beside the page: still waits
        #expect(swipe.move(dx: -50, dy: 30) == 1)
        #expect(swipe.move(dx: -250, dy: 30) == 0.5)
        #expect(swipe.lift(speed: 0) == .pageLift(velocity: 0))
    }
}
