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
@MainActor @Suite(.serialized, .windowTurn) struct InnerStripAfterCloseTests {
    typealias Rig = InnerFrameRateTests.Rig

    static func wait(_ seconds: Double) async throws { try await BrightnessFadeTests.wait(seconds) }
    static var now: Double { Date.timeIntervalSinceReferenceDate }

    /// An album's own flat colour (`flatCover(name)`), 0...255.
    static func colour(_ name: String) -> (r: Int, g: Int, b: Int) {
        let cover = PocketSnapshotTests.flatCover(name)!
        var px = [UInt8](repeating: 0, count: 4)
        px.withUnsafeMutableBytes { raw in
            let c = CGContext(data: raw.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            c?.draw(cover, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return (Int(px[0]), Int(px[1]), Int(px[2]))
    }

    /// Where an album's cover (album 4's unless named) is drawn: the mean x, in window points,
    /// of the pixels in its own colour, and how many there are. CLA-409: only above the Now
    /// Playing bar, as the bar shows the playing song's small cover in the same colour; and in
    /// the colour with up to 25 % black over it, as `InnerStripPose` darkens a cover on its way to
    /// the side (`dark`, 20 % on the first side cover). With the full colour only, the drags below
    /// lost the cover after move 6 and read the bar's small cover (runs 51962801626, 51985201908).
    static func coverX(_ rig: Rig, _ name: String = "c4") throws -> (x: Double, count: Int) {
        coverX(in: try picture(rig), rig, name)
    }

    /// The window's picture now.
    static func picture(_ rig: Rig) throws -> CGImage {
        try #require(CoverEdgeTests.windowImage(rig.window), "no window picture")
    }

    /// Where an album's cover is drawn in a picture of the window taken before.
    static func coverX(in image: CGImage, _ rig: Rig, _ name: String) -> (x: Double, count: Int) {
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { raw in
            let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            c?.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        let want = colour(name)
        // Black over a colour keeps its red and blue in step with its green.
        let red = Double(want.r) / Double(want.g), blue = Double(want.b) / Double(want.g)
        let darkest = want.g * 3 / 4, lightest = min(want.g + 10, 255)
        let k = Double(w) / Double(rig.window.frame.width)
        let barTop = min(Int(InnerMeasures.duo.barTop * k), h)
        var sum = 0, n = 0
        for y in stride(from: 0, to: barTop, by: 2) {
            for x in stride(from: 0, to: w, by: 2) {
                let i = (y * w + x) * 4
                let g = Int(bytes[i + 1])
                guard g >= darkest && g <= lightest else { continue }  // most pixels end here: a quick search
                if abs(Double(bytes[i]) - Double(g) * red) <= 5 && abs(Double(bytes[i + 2]) - Double(g) * blue) <= 5 {
                    sum += x; n += 1
                }
            }
        }
        return (n == 0 ? -1 : Double(sum) / Double(n) / k, n)
    }

    /// A slow drag of 12 moves, 0.04 of an album each, one a frame: where album 4's cover is
    /// drawn after each move. Then the finger lifts and the strip goes back to album 4.
    static func drag(_ rig: Rig, _ name: String) async throws -> [Double] {
        var xs: [Double] = []
        for i in 1...12 {
            rig.send(.flowDrag(travel: -0.04 * Double(i)))
            // A window read can lag a frame behind the state (runs 51382011162, 51386534762):
            // reads until two in a row agree (at most 6), so each move is read where it is drawn.
            try await wait(2.0 / 60)
            var (x, n) = try coverX(rig)
            for _ in 0..<5 {
                try await wait(1.0 / 60)
                let again = try coverX(rig)
                if abs(again.x - x) < 0.5 { break }
                (x, n) = again
            }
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

    /// Each move's cover place against the same move of the drag never opened.
    static func compare(_ xs: [Double], _ want: [Double], _ name: String) {
        let gaps = zip(xs, want).map { abs($0 - $1) }
        let moved = abs((want.last ?? 0) - (want.first ?? 0))
        // CLA-409: the finger moves the same way each time, so a move with no step was not read from the cover.
        let steps = zip(want, want.dropFirst()).map { $0 - $1 }
        #expect(steps.allSatisfy { $0 > 3 }, "the drag never opened does not move the cover at each move: \(want.map { Int($0) })")
        print("Inner strip after close \(name): off by \(gaps.map { Int($0) }) (the drag moves the cover \(Int(moved)) pt)")
        #expect(moved > 20, "the drag hardly moves the cover: \(Int(moved)) pt")
        let most = gaps.max() ?? 0
        #expect(most <= 6, "\(name): album 4's cover is drawn \(Int(most)) pt from where the drag puts it")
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

    /// The glide's frame reads (`x` nil: album 6's colour is not in the picture; `left`: albums
    /// the strip still is from album 6) and where album 6's cover rests.
    typealias Glide = (reads: [(x: Double?, left: Double)], rest: Double)

    /// #1260 follow-up: a tap on a side cover glides the strip to it. The tap goes to album 6,
    /// two albums away, so the glide spans several frame reads even on a loaded Mac (run
    /// 51411080206 read one frame early in a one-album glide). For each frame read in the
    /// glide's first 0.4 s: where album 6's cover is drawn, and how far (in albums) the strip's
    /// place still is from album 6 just after the window's picture is taken. CLA-404: the albums
    /// left are counted before the picture's pixels are searched, as that search is slow on a
    /// loaded runner (run 51929165671: a picture of the glide's start, 207 pt, was counted at
    /// 0.34 albums left). Then where the cover rests.
    /// CLA-409: `coverX` finds a cover up to the first side place. Album 6 starts one further
    /// out, darker and partly covered, so an early read may find none (run 51957160257).
    /// `jump`: the window draws the old fault (`theOldJumpIsStillFound`), album 6 in the middle at
    /// once, while the albums left are those of the real glide.
    static func tapSix(_ rig: Rig, _ name: String, jump: Bool = false) async throws -> Glide {
        var glide = rig.model.state
        if jump {  // the same tap 3 s ago: its glide has ended; the window has time to draw it
            var ended = glide
            let before = Dependencies(now: { Date.timeIntervalSinceReferenceDate - 3 }, random: { _ in 0 })
            _ = reduce(&ended, .flowTap(index: 6), before)
            rig.model.state = ended
            try await wait(0.5)
        }
        _ = reduce(&glide, .flowTap(index: 6), InnerFrameRateTests.live)
        #expect(glide.inner.glide != nil, "\(name): the tap did not start a glide")
        if !jump { rig.model.state = glide }
        let start = now
        var reads: [(x: Double?, left: Double)] = [], first: CGImage?
        while now - start < 0.4 {
            try await wait(1.0 / 60)
            let image = try picture(rig)
            let left = abs(glide.innerPlace(at: now) - 6)
            let (x, n) = coverX(in: image, rig, "c6")
            reads.append((n > 50 ? x : nil, left))
            first = first ?? image
        }
        try await wait(2)  // the glide has rested
        let (rest, n) = try coverX(rig, "c6")
        try #require(n > 50, "\(name): album 6's cover not found at rest (\(n) pixels)")
        let places = reads.map { read in read.x.map { String(Int($0)) } ?? "none" }
        print("Inner strip tap \(name): album 6 x \(places), albums left \(reads.map { String(format: "%.2f", $0.left) }), at rest \(Int(rest))")
        if let first { try saveFirst(first, rig, name) }
        return (reads, rest)
    }

    /// CLA-409: the first picture read in the glide, for `SNAPSHOT_DIR`, and what it shows of
    /// albums 4 and 6. Its pictures showed what early reads found at 207 pt, left of the middle:
    /// the small cover in the Now Playing bar, as the tap puts album 6's song there at once.
    static func saveFirst(_ image: CGImage, _ rig: Rig, _ name: String) throws {
        let four = coverX(in: image, rig, "c4"), six = coverX(in: image, rig, "c6")
        print("Inner strip tap \(name), first read: album 4 x \(Int(four.x)) (\(four.count) pixels), album 6 x \(Int(six.x)) (\(six.count) pixels)")
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        let file = "inner-strip-tap-first-\(name.replacingOccurrences(of: " ", with: "-")).png"
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(file))
    }

    /// The reads that show a jump to the middle: the strip is still more than half an album from
    /// album 6, but the cover is drawn less than 20 pt from its rest. A fixed bound, as the
    /// cover's mean x is not in step with the place (side covers are packed and turned; run
    /// 51411080206 read 263 pt off at 0.53 album left and 11 pt after a close). A window read can
    /// lag behind the state (runs 51382011162, 51386534762), which only puts the cover farther,
    /// so this bound holds. CLA-409: in the middle the cover is always found, so a read that
    /// finds none of it shows no jump.
    static func jumps(_ got: Glide) -> [String] {
        got.reads.enumerated().compactMap { k, read in
            guard read.left > 0.5, let x = read.x, abs(x - got.rest) < 20 else { return nil }
            return "read \(k): album 6's cover is \(Int(abs(x - got.rest))) pt from its rest while the strip is \(String(format: "%.2f", read.left)) albums away: it jumped to the middle"
        }
    }

    /// CLA-404: a new screen, made ready by `prepare`, then the tap on album 6: the jumps found.
    /// A slow runner can make no read early in the glide (no read with more than 0.5 albums
    /// left): then the case is made again from a new screen, at most 3 times. A jump to the
    /// middle is found at the first try that has an early read, so the retry hides no fault.
    static func tapCase(_ name: String, jump: Bool = false, _ prepare: @MainActor (Rig) async throws -> Void) async throws -> [String] {
        for attempt in 1...3 {
            let rig = Rig(InnerFrameRateTests.resting())
            defer { rig.close() }
            try await prepare(rig)
            let got = try await tapSix(rig, name, jump: jump)
            if got.reads.contains(where: { $0.left > 0.5 }) { return jumps(got) }
            print("Inner strip tap \(name): no read early in the glide on try \(attempt)")
        }
        Issue.record("\(name): no frame was read early in the glide")
        return []
    }

    @Test func aTapOnASideCoverJustAfterACloseGlidesAsBeforeTheOpen() async throws {
        let never = try await Self.tapCase("never opened") { _ in try await Self.wait(0.5) }
        #expect(never.isEmpty, "never opened: \(never)")
        let after = try await Self.tapCase("after close") { rig in
            try await Self.open(rig)
            rig.send(.albumClose)
            #expect(!rig.model.state.inner.open)
            try await Self.wait(0.4)  // the cover looks closed; its spring has not rested yet
        }
        #expect(after.isEmpty, "after close: \(after)")
    }

    /// CLA-409: the check above must find the old fault. The window draws it: album 6 is in the
    /// middle from the tap on, while the glide is still on its way.
    @Test func theOldJumpIsStillFound() async throws {
        let found = try await Self.tapCase("old jump", jump: true) { _ in try await Self.wait(0.5) }
        #expect(!found.isEmpty, "a jump to the middle was drawn and not found")
    }
}
