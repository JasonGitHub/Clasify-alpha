import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1260 (Jason's recording, 00:23 JST 12-24): on the album screen a swipe moves the covers
/// smoothly, but right after an album was opened and closed, the next swipe made the middle
/// cover stay put and then jump to the next album. These tests draw the real `InnerAlbumScreen`
/// in a window, make the same slow drag once on a screen never opened and once just after a
/// close (by the close action and by a page swipe), and read where the middle album's cover is
/// drawn in each frame: the two drags must draw the same.
@MainActor @Suite(.serialized) struct InnerStripAfterCloseTests {
    typealias Rig = InnerFrameRateTests.Rig

    static func wait(_ seconds: Double) async throws { try await BrightnessFadeTests.wait(seconds) }
    static var now: Double { Date.timeIntervalSinceReferenceDate }

    /// The middle album's own flat colour (`flatCover("c4")`), 0...255.
    static let colour: (r: Int, g: Int, b: Int) = {
        let cover = PocketSnapshotTests.flatCover("c4")!
        var px = [UInt8](repeating: 0, count: 4)
        px.withUnsafeMutableBytes { raw in
            let c = CGContext(data: raw.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            c?.draw(cover, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return (Int(px[0]), Int(px[1]), Int(px[2]))
    }()

    /// Where album 4's cover is drawn: the mean x, in window points, of the pixels in its own
    /// colour, and how many there are.
    static func coverX(_ rig: Rig) throws -> (x: Double, count: Int) {
        let image = try #require(CoverEdgeTests.windowImage(rig.window), "no window picture")
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { raw in
            let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            c?.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        let want = colour
        var sum = 0, n = 0
        for y in stride(from: 0, to: h, by: 2) {
            for x in stride(from: 0, to: w, by: 2) {
                let i = (y * w + x) * 4
                if abs(Int(bytes[i]) - want.r) <= 10 && abs(Int(bytes[i + 1]) - want.g) <= 10 && abs(Int(bytes[i + 2]) - want.b) <= 10 {
                    sum += x; n += 1
                }
            }
        }
        let k = Double(w) / Double(rig.window.frame.width)
        return (n == 0 ? -1 : Double(sum) / Double(n) / k, n)
    }

    /// A slow drag of 12 moves, 0.04 of an album each, one a frame: where album 4's cover is
    /// drawn after each move. Then the finger lifts and the strip goes back to album 4.
    static func drag(_ rig: Rig, _ name: String) async throws -> [Double] {
        var xs: [Double] = []
        for i in 1...12 {
            rig.send(.flowDrag(travel: -0.04 * Double(i)))
            try await wait(1.0 / 60)
            let (x, n) = try coverX(rig)
            try #require(n > 50, "\(name) move \(i): album 4's cover not found (\(n) pixels)")
            xs.append(x)
        }
        print("Inner strip after close \(name): cover x \(xs.map { Int($0) })")
        rig.send(.flowLift(velocity: 0))
        try await wait(1.5)
        return xs
    }

    /// The same drag on a screen never opened: where the cover should be.
    static func control() async throws -> [Double] {
        let rig = Rig(InnerFrameRateTests.resting())
        defer { rig.close() }
        try await wait(0.5)
        return try await drag(rig, "never opened")
    }

    static func open(_ rig: Rig) async throws {
        try await wait(0.5)
        rig.send(.flowTap(index: 4))  // the middle album opens
        let open = try #require(rig.model.state.inner.move)
        #expect(rig.model.state.inner.open)
        try await wait(max(InnerAlbumScreen.restTime(open) - now, 0) + 0.3)
    }

    /// Each frame's cover place against the drag never opened, at the same move or the one
    /// before or after: a window read can lag one frame behind the state (run 51382011162: the
    /// same drag read twice differed by up to 51 pt at one move, never more than a move apart).
    static func compare(_ xs: [Double], _ want: [Double], _ name: String) {
        let gaps = xs.indices.map { i in
            (max(0, i - 1)...min(want.count - 1, i + 1)).map { abs(xs[i] - want[$0]) }.min() ?? .infinity
        }
        let moved = abs((want.last ?? 0) - (want.first ?? 0))
        print("Inner strip after close \(name): off by \(gaps.map { Int($0) }) (the drag moves the cover \(Int(moved)) pt)")
        #expect(moved > 20, "the drag hardly moves the cover: \(Int(moved)) pt")
        let most = gaps.max() ?? 0
        #expect(most <= 8, "\(name): album 4's cover is drawn \(Int(most)) pt from where the drag puts it")
    }

    @Test func aDragJustAfterACloseMovesTheMiddleCoverAsBeforeTheOpen() async throws {
        let want = try await Self.control()
        let rig = Rig(InnerFrameRateTests.resting())
        defer { rig.close() }
        try await Self.open(rig)
        rig.send(.albumClose)  // a tap beside the page
        #expect(!rig.model.state.inner.open)
        try await Self.wait(0.5)  // the cover looks closed; its spring has not rested yet
        Self.compare(try await Self.drag(rig, "after close"), want, "after close")
    }

    @Test func aDragJustAfterASwipeCloseMovesTheMiddleCoverAsBeforeTheOpen() async throws {
        let want = try await Self.control()
        let rig = Rig(InnerFrameRateTests.resting())
        defer { rig.close() }
        try await Self.open(rig)
        rig.send(.pageDrag(progress: 0.3))  // a swipe folds the page back
        rig.send(.pageLift(velocity: 0))
        #expect(!rig.model.state.inner.open)
        try await Self.wait(0.4)
        Self.compare(try await Self.drag(rig, "after swipe close"), want, "after swipe close")
    }

    @Test func aDragLongAfterACloseMovesTheMiddleCoverAsBeforeTheOpen() async throws {
        let want = try await Self.control()
        let rig = Rig(InnerFrameRateTests.resting())
        defer { rig.close() }
        try await Self.open(rig)
        rig.send(.albumClose)
        try await Self.wait(2)  // the close has rested
        Self.compare(try await Self.drag(rig, "long after close"), want, "long after close")
    }
}
