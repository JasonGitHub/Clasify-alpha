import Foundation
import Testing
@testable import ClasifyCore

/// #1170: the Duo inner display's album strip poses, against the spec's sizes and the mock's
/// formulas (flow.js, second phone, `DEEP: 22`).
struct InnerStripPoseTests {
    func close(_ a: Double, _ b: Double, _ what: String = "") {
        #expect(abs(a - b) < 1e-9, "\(what): \(a) vs \(b)")
    }

    /// The side covers fade by one number as the album opens (the skin fades them as one picture).
    @Test func theSideCoversFadeOutByTwoThirdsOpen() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSideCoversFadeOutByTwoThirdsOpen") }

        close(InnerStripPose.sideOpacity(open: 0), 1)
        close(InnerStripPose.sideOpacity(open: 0.5), 0.25)
        close(InnerStripPose.sideOpacity(open: 0.7), 0)
        let side = try #require(InnerStripPose.cover(5, place: 4, open: 0.5))
        close(side.opacity, InnerStripPose.sideOpacity(open: 0.5), "a side cover")
        let middle = try #require(InnerStripPose.cover(4, place: 4, open: 0.5))
        close(middle.opacity, 1, "the middle cover")
    }

    @Test func theMiddleCoverIsFlatAndInFront() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMiddleCoverIsFlatAndInFront") }

        let c = try #require(InnerStripPose.cover(5, place: 5))
        #expect(c == InnerStripPose.Cover(x: 0, back: 0, angle: 0, order: 200, opacity: 1, dark: 0, shade: 0, shadeSide: 1, edge: 1))
        close(c.scale, 1)
    }

    @Test func theSpacingIsJasonsOf0118() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSpacingIsJasonsOf0118") }

        #expect(InnerStripPose.top == 92 && InnerStripPose.side == 340 && InnerStripPose.center == 475.5)
        #expect(InnerStripPose.titleGap == 30 && InnerStripPose.titleLine == 33 && InnerStripPose.subtitleGap == 7)
    }

    @Test func theSideCoversFollowTheSpec() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSideCoversFollowTheSpec") }

        // The first one 250 from the center, 180 back, turned 65 degrees, 20 % dark, no shade.
        let first = try #require(InnerStripPose.cover(6, place: 5))
        close(first.x, 250); close(first.back, 180); close(first.angle, -65); close(first.dark, 0.2)
        close(first.shade, 0); close(first.edge, 1); #expect(first.order == 180)
        close(first.scale, 1400.0 / 1580)
        // Then 44 more out and 22 more back each, 10 % darker, with the shade of the one in front.
        let third = try #require(InnerStripPose.cover(8, place: 5))
        close(third.x, 338); close(third.back, 224); close(third.angle, -65); close(third.dark, 0.4)
        close(third.shade, 1); close(third.edge, 0.4); #expect(third.order == 140)
        // 5 on each side and the next coming in; dark at most 64 %.
        let sixth = try #require(InnerStripPose.cover(11, place: 5))
        close(sixth.dark, 0.64)
        #expect(InnerStripPose.cover(11, place: 4.99) == nil)
    }

    @Test func theLeftSideIsTheMirror() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLeftSideIsTheMirror") }

        for (right, left) in [(6, 4), (7, 3), (9, 1)] {
            let r = try #require(InnerStripPose.cover(right, place: 5)), l = try #require(InnerStripPose.cover(left, place: 5))
            close(l.x, -r.x); close(l.angle, -r.angle); close(l.back, r.back); close(l.dark, r.dark)
            #expect(l.order == r.order && l.shadeSide == -1 && r.shadeSide == 1)
        }
    }

    @Test func halfWayACoverIsHalfTurnedWithNoJerk() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) halfWayACoverIsHalfTurnedWithNoJerk") }

        let half = try #require(InnerStripPose.cover(6, place: 5.5))
        close(half.x, 138.25); close(half.back, 90); close(half.angle, -65 * sin(.pi / 4)); close(half.dark, 0.1)
        // Where a cover joins the stack (one away), both rules give the same place.
        let a = try #require(InnerStripPose.cover(6, place: 5.0000001)), b = try #require(InnerStripPose.cover(6, place: 4.9999999))
        #expect(abs(a.x - b.x) < 1e-4 && abs(a.back - b.back) < 1e-4)
    }

    @Test func anOpenAlbumPushesTheSideCoversOutAndHidesThem() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOpenAlbumPushesTheSideCoversOutAndHidesThem") }

        let c = try #require(InnerStripPose.cover(6, place: 5, open: 0.5))
        close(c.x, 400); close(c.opacity, 0.25)
        let middle = try #require(InnerStripPose.cover(5, place: 5, open: 0.5))
        close(middle.opacity, 1)  // the middle stays
        #expect(InnerStripPose.cover(5, place: 5, open: 1) == nil)  // the open album draws it
    }

    @Test func theCoversToDrawComeBackToFront() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCoversToDrawComeBackToFront") }

        let atStart = InnerStripPose.covers(count: 18, place: 0)
        #expect(atStart.map(\.index) == [6, 5, 4, 3, 2, 1, 0])
        let middle = InnerStripPose.covers(count: 18, place: 8)
        #expect(middle.count == 13 && middle.last?.index == 8)
        #expect(InnerStripPose.covers(count: 0, place: 0).isEmpty)
        #expect(InnerStripPose.covers(count: 3, place: -0.3).map(\.index) == [2, 1, 0])  // the ends' give
    }

    @Test func theBackgroundFadesToTheNextAlbum() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theBackgroundFadesToTheNextAlbum") }

        for (place, album, next, share) in [(2.25, 2, 3, 0.25), (-0.3, 0, 1, 0), (17.2, 17, 17, 0)] {
            let b = try #require(InnerStripPose.background(place: place, count: 18))
            #expect(b.album == album && b.next == next, "\(place)")
            close(b.share, share, "\(place)")
        }
        #expect(InnerStripPose.background(place: 0, count: 0) == nil)
    }

    @Test func theTitleFadesBetweenCoversAndAsTheAlbumOpens() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTitleFadesBetweenCoversAndAsTheAlbumOpens") }

        let t = try #require(InnerStripPose.title(place: 4.8, count: 18))
        #expect(t.album == 5); close(t.opacity, 0.6); close(t.x, 18)
        let opening = try #require(InnerStripPose.title(place: 4.8, count: 18, open: 0.2))
        close(opening.opacity, 0.24)
        let halfWay = try #require(InnerStripPose.title(place: 4.5000001, count: 18))
        #expect(halfWay.opacity < 1e-6, "half way: \(halfWay.opacity)")
        #expect(InnerStripPose.title(place: 0, count: 0) == nil)
    }
}
