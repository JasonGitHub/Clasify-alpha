import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1247 (Jason's recording of build 176): on the sideways album screen a fast swipe cut the
/// background hard: the neutral dark, one album's colour for 3 frames, the dark again, the next
/// album's colour. Spec 9: "the middle album's own blurred cover, dark, fading to the next one
/// during a swipe". These tests draw the real `InnerBackground` in a window, let it rest on the
/// first album, then move its place frame by frame (60 a second), and read the colour Core
/// Animation shows at one point of the background each frame. The pictures are put in the
/// cache before the move (`ready`), so no test waits on the background's own making.
///
/// The rule (Designer 2, 12-23): the colour aims at the blend by the strip's place and eases
/// to it in about 0.25 s, however fast the strip moves; a picture not ready keeps the last
/// ready colour; the neutral dark never shows between two albums that have covers.
/// With `SNAPSHOT_DIR` set, every frame read is saved under `inner-bg-glide/` for the design check.
@MainActor @Suite(.serialized, .windowTurn) struct InnerBackgroundGlideTests {
    final class Model: ObservableObject {
        @Published var place: Double
        init(place: Double) { self.place = place }
    }

    static let size = InnerAlbumScreenSnapshotTests.side
    /// The point read: in the background, above the strip, left of the middle cover.
    static let point = CGPoint(x: 120, y: 14)

    struct Scene: View {
        @ObservedObject var model: Model
        let state: AppState
        let cache: InnerBackdropCache
        let art: Artwork
        var body: some View {
            InnerBackground(state: state, place: model.place, pixels: 472, cache: cache)
                .environment(\.artwork, art)
                .frame(width: InnerBackgroundGlideTests.size.width, height: InnerBackgroundGlideTests.size.height)
        }
    }

    @MainActor final class Rig {
        let model = Model(place: 0)
        let cache = InnerBackdropCache()
        let window: NSWindow
        let reads = TestWindow.Reads()

        /// `shows` false: the window stays closed, so the background never draws a frame.
        init(_ state: AppState, art: Artwork, ready: [Int] = [], shows: Bool = true) {
            window = TestWindow.make(size: InnerBackgroundGlideTests.size)
            // The background pictures of albums `ready`, made before the window shows.
            let albums = state.coverFlowAlbums
            for i in ready {
                guard let cover = PocketSnapshotTests.flatCover("c\(i)"),
                      let p = InnerBackdropSource.picture(of: cover) else { continue }
                cache.add(p.image, tint: p.tint, for: albums[i].id, keeping: albums.map(\.id))
            }
            if shows { TestWindow.show(window, Scene(model: model, state: state, cache: cache, art: art)) }
        }

        /// Moves the strip to `place`; the time just before, for `rest(_:moved:)`.
        func go(_ place: Double) -> Double {
            let now = Date.timeIntervalSinceReferenceDate
            model.place = place
            return now
        }

        func close() {
            reads.print("inner background glide")
            window.orderOut(nil)
            window.close()
        }

        /// The colour shown at `point` now, 0...255; the window's picture is saved as `name`.
        func shown(_ name: String? = nil) -> (r: Int, g: Int, b: Int)? {
            reads.record(window)
            guard let image = CoverEdgeTests.windowImage(window) else { return nil }
            if let name { InnerBackgroundGlideTests.save(image, name) }
            return Self.patch(image, y: InnerBackgroundGlideTests.point.y)
        }

        /// #1270 (log only): the colour at `point` in the app's own layer tree now, drawn by
        /// `CALayer.render(in:)` in the test, not read from the window server. If this read has the
        /// new album while the window read has the old one, the app drew the new frame and the
        /// window read was stale (a test fault). If both have the old album, the app's own layers
        /// stayed old (an app fault). `flipped` reads the same point from the other edge, in case
        /// the layer tree draws upside down; the rest reads before tell which one is right.
        func layerShown() -> (top: RGB, flipped: RGB)? {
            guard let layer = window.contentView?.layer else { return nil }
            let scale = window.backingScaleFactor
            let w = Int(layer.bounds.width * scale), h = Int(layer.bounds.height * scale)
            guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.scaleBy(x: scale, y: scale)
            layer.render(in: ctx)
            guard let image = ctx.makeImage(), let top = Self.patch(image, y: InnerBackgroundGlideTests.point.y),
                  let flipped = Self.patch(image, y: InnerBackgroundGlideTests.size.height - InnerBackgroundGlideTests.point.y)
            else { return nil }
            return (top, flipped)
        }

        /// The 5 x 5 average at `point.x` and `y` (points from the top) of `image`.
        static func patch(_ image: CGImage, y py: CGFloat) -> RGB? {
            let w = image.width, h = image.height
            var bytes = [UInt8](repeating: 0, count: w * h * 4)
            bytes.withUnsafeMutableBytes { raw in
                let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                ctx?.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            // Average a 5 x 5 patch, so the grain (0 to 7 / 255) does not count.
            let k = Double(w) / Double(InnerBackgroundGlideTests.size.width)
            let cx = Int(InnerBackgroundGlideTests.point.x * k), cy = min(max(Int(py * k), 2), h - 3)
            var sum = (0, 0, 0)
            for y in cy - 2...cy + 2 {
                for x in cx - 2...cx + 2 {
                    let i = (y * w + x) * 4
                    sum.0 += Int(bytes[i]); sum.1 += Int(bytes[i + 1]); sum.2 += Int(bytes[i + 2])
                }
            }
            return (sum.0 / 25, sum.1 / 25, sum.2 / 25)
        }
    }

    static func state() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        _ = reduce(&s, .screenShape(.wide), InnerSleeveSnapshotTests.at(100))
        return s
    }

    typealias RGB = (r: Int, g: Int, b: Int)

    static func wait(_ seconds: Double) async throws { try await BrightnessFadeTests.wait(seconds) }

    static func far(_ a: RGB, _ b: RGB) -> Int { abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b) }

    static func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let folder = URL(fileURLWithPath: dir).appendingPathComponent("inner-bg-glide")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("\(name).png"))
        }
    }

    struct NoRest: Error {}

    /// #1270: waits until the background shows its colour at rest: the ease aimed after
    /// `moved` (the time `Rig.go` gave; nil when the place did not change), it has settled, and
    /// the clock drew a frame at or after its settle time; then one more frame for the window
    /// server. A fixed wait was not enough: on a slow CI Mac a 0.6 s wait took 4 s, and the read
    /// ran before the late settled frame was drawn (run 51587443571). Fails after `looks` looks.
    static func rest(_ rig: Rig, moved: Double?, _ what: String) async throws {
        if let why = try await unrest(rig, moved: moved) {
            Issue.record("\(what): \(why)")
            throw NoRest()
        }
        try await wait(1.0 / 60)
    }

    /// The most looks `rest` takes, 1/60 s apart: 5 s on a free main thread. Looks, not seconds:
    /// a picture test of another suite can hold the main thread for over 5 s, and the background
    /// cannot draw in that time (runs 52288820174, 52294510693, 52303218985). Such a hold is one look.
    static let looks = 300

    /// Looks until the background is at rest: nil, or why it is not. `clockFrom` gives the rule
    /// before, for `aBusyMainThreadDoesNotEndTheWait` only: 5 s of clock time from then.
    static func unrest(_ rig: Rig, moved: Double?, clockFrom: Double? = nil) async throws -> String? {
        var look = 0
        while true {
            try await wait(1.0 / 60)
            look += 1
            let ease = rig.cache.ease, now = Date.timeIntervalSinceReferenceDate
            let aimed = moved.map { ease.since >= $0 } ?? true
            if !ease.isEmpty, aimed, ease.settled(at: now), rig.cache.lastFrameDate >= ease.settleTime { return nil }
            if clockFrom.map({ CACurrentMediaTime() - $0 >= 5 }) ?? (look >= looks) {
                return "no settled frame drawn in \(look) looks (aimed after the move \(aimed), settled \(ease.settled(at: now)), "
                    + "last frame \(String(format: "%.2f", ease.settleTime - rig.cache.lastFrameDate)) s before the settle)"
            }
        }
    }

    /// Holds the main thread, as a long picture test does: nothing draws.
    static func holdMainThread(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    /// The neutral dark at the point: the same view with no covers in memory.
    static func base() async throws -> RGB {
        let bare = Rig(state(), art: .none)
        defer { bare.close() }
        try await rest(bare, moved: nil, "base")
        return try #require(bare.shown(), "no window picture")
    }

    /// Moves `rig` from `from` to `to` by `step` each frame; the colour of each frame.
    static func move(_ rig: Rig, from: Double, to: Double, step: Double, _ name: String) async throws -> [(place: Double, color: RGB, time: Double)] {
        rig.model.place = from
        try await wait(0.6)
        var frames: [(place: Double, color: RGB, time: Double)] = []
        var place = from, n = 0
        while (step > 0 && place < to) || (step < 0 && place > to) {
            place = step > 0 ? min(place + step, to) : max(place + step, to)
            rig.model.place = place
            try await wait(1.0 / 60)
            let c = try #require(rig.shown(String(format: "%@-%03d", name, n)), "no window picture at place \(place)")
            frames.append((place, c, CACurrentMediaTime()))
            n += 1
        }
        let steps = zip(frames.dropFirst(), frames).map { far($0.color, $1.color) }
        print("Inner background glide \(name): colours \(frames.map { "\(String(format: "%.2f", $0.place)) \($0.color)" })")
        print("Inner background glide \(name): steps \(steps)")
        return frames
    }

    /// A (#1247, 7.9 s and 9.8 s of the recording): crossing from one album to the next with both
    /// pictures ready, the colour went back to the old album's for one frame. A slow drag over
    /// the crossing from album 1 to album 2 (their colours differ most of the first albums)
    /// moves the blend 0.02 a frame: each frame's change stays small.
    @Test func aSlowCrossingWithBothPicturesReadyNeverJumpsBack() async throws {
        let rig = Rig(Self.state(), art: InnerAlbumScreenSnapshotTests.art, ready: [0, 1, 2, 3])
        defer { rig.close() }
        try await Self.rest(rig, moved: rig.go(1), "album 1")
        let one = try #require(rig.shown("a-rest-1"))
        let layerOne = rig.layerShown()
        let framesBefore = rig.cache.frames, moved = CACurrentMediaTime()
        try await Self.rest(rig, moved: rig.go(2), "album 2")
        let two = try #require(rig.shown("a-rest-2"))
        let layerTwo = rig.layerShown()
        print("Inner background glide a: album 1 \(one), album 2 \(two)")
        // #1270 (log only): the same reads from the app's own layers, the frames the
        // background's clock drew since the move, and the real time of the read.
        print("Inner background glide a: layer read album 1 \(layerOne.map { "\($0)" } ?? "none"), album 2 \(layerTwo.map { "\($0)" } ?? "none"); "
            + "\(rig.cache.frames - framesBefore) frames drawn since the move, read \(String(format: "%.2f", CACurrentMediaTime() - moved)) s after it")
        if Self.far(one, two) < 20 {  // #1270: the stale read; when does the window read turn?
            for wait in [1.0 / 60, 0.1, 0.3] {
                try await Self.wait(wait)
                let again = rig.shown()
                print("Inner background glide a: window \(again.map { "\($0)" } ?? "none"), layer \(rig.layerShown().map { "\($0)" } ?? "none"), "
                    + "\(rig.cache.frames - framesBefore) frames, \(String(format: "%.2f", CACurrentMediaTime() - moved)) s after the move")
            }
        }
        // #1270 (log only): run 51391865540 read album 1's colour here once. The ease's state
        // and a second read 1.4 s later tell a screen that stayed old from a stale window read.
        let ease = rig.cache.ease, now = Date.timeIntervalSinceReferenceDate
        print("Inner background glide a: ease target \(ease.target), \(String(format: "%.2f", now - ease.since)) s since its start, settled \(ease.settled(at: now)), weights now \(ease.weights(at: now))")
        try await Self.wait(1.4)
        let later = try #require(rig.shown("a-rest-2-later"))
        print("Inner background glide a: album 2 again 2 s after the move \(later)")
        // The two albums' colours differ enough that a jump back would show.
        try #require(Self.far(one, two) >= 20, "albums 1 and 2 too alike: \(one) \(two)")
        let frames = try await Self.move(rig, from: 1.7, to: 2.3, step: 0.02, "a-drag")
        let steps = zip(frames.dropFirst(), frames).map { Self.far($0.color, $1.color) }
        let most = steps.max() ?? 0
        #expect(most <= max(8, Self.far(one, two) / 4), "the colour jumped \(most) in one frame (steps \(steps))")
    }

    /// B (#1247, 3.4 s, 3.7 s, 4.5 s, 5.9 s, 13.2 s of the recording): the neutral dark showed
    /// between albums. Album 3's cover is still loading; the others' pictures are ready. A drag
    /// over album 3 must keep the last ready colour, never the dark.
    @Test func aDragPastACoverStillLoadingNeverShowsTheDark() async throws {
        let base = try await Self.base()
        let loading = Artwork({ $0 == "c3" ? nil : PocketSnapshotTests.flatCover($0) }, pending: { $0 == "c3" })
        let rig = Rig(Self.state(), art: loading, ready: [0, 1, 2, 4, 5, 6])
        defer { rig.close() }
        let frames = try await Self.move(rig, from: 1.5, to: 5.5, step: 0.05, "b-drag")
        let dark = frames.enumerated().filter { Self.far($0.element.color, base) <= 6 }.map(\.offset)
        print("Inner background glide b: base \(base); frames at the dark \(dark)")
        #expect(dark.isEmpty, "the background showed the neutral dark at frames \(dark) of \(frames.count)")
    }

    /// C: a fast glide (0.34 of an album a frame) over albums whose pictures are ready: no frame
    /// at the dark, and no frame changes more than about a third of two neighbours' difference.
    @Test func aFastGlideEasesFromAlbumToAlbumWithNoCut() async throws {
        let base = try await Self.base()
        let rig = Rig(Self.state(), art: InnerAlbumScreenSnapshotTests.art, ready: Array(0...6))
        defer { rig.close() }
        var rest: [RGB] = []
        for i in 0...6 {
            let moved = rig.go(Double(i))
            try await Self.rest(rig, moved: i == 0 ? nil : moved, "album \(i)")
            rest.append(try #require(rig.shown("c-rest-\(i)")))
        }
        let apart = zip(rest.dropFirst(), rest).map { Self.far($0, $1) }.max() ?? 0
        print("Inner background glide c: rest colours \(rest); most apart \(apart)")
        let spread = rest.flatMap { a in rest.map { Self.far(a, $0) } }.max() ?? 0
        let frames = try await Self.move(rig, from: 0, to: 6, step: 0.34, "c-glide")
        let dark = frames.enumerated().filter { Self.far($0.element.color, base) <= 6 }.map(\.offset)
        #expect(dark.isEmpty, "the background showed the neutral dark at frames \(dark) of \(frames.count)")
        // The ease moves at most `1 - exp(-dt / tau)` of the way in `dt` seconds, and the way is
        // at most the widest gap between two albums (`spread`): a busy CI Mac reads the window
        // late, so the bound uses the time measured between two reads. A cut (the old code) moves
        // the whole way at once.
        for (b, a) in zip(frames.dropFirst(), frames) {
            let dt = b.time - a.time
            let most = Double(spread) * (1 - exp(-dt / InnerBackdropEase.tau)) + 4
            let step = Self.far(a.color, b.color)
            #expect(Double(step) <= most, "the colour moved \(step) in \(Int(dt * 1000)) ms at place \(b.place) (at most \(Int(most)))")
        }
        print("Inner background glide c: spread \(spread); ms between reads \(zip(frames.dropFirst(), frames).map { Int(($0.time - $1.time) * 1000) })")
    }

    /// The frame clock runs only while the colour moves: at rest after a move it draws no more
    /// frames. Also prints the background's draw cost per frame during a drag (#1248 is open on
    /// the same screen).
    @Test func theClockStopsAtRestAndADragFrameStaysCheap() async throws {
        let rig = Rig(Self.state(), art: InnerAlbumScreenSnapshotTests.art, ready: Array(0...6))
        defer { rig.close() }
        try await Self.wait(0.6)
        let clock = ContinuousClock()
        var spent = Duration.zero
        var place = 1.0
        for _ in 0..<60 {
            place += 0.03
            rig.model.place = place
            spent += clock.measure {
                rig.window.contentView?.layoutSubtreeIfNeeded()
                rig.window.displayIfNeeded()
            }
            try await Self.wait(1.0 / 60)
        }
        let ms = Double(spent.components.attoseconds) / 1e15 / 60 + Double(spent.components.seconds) * 1000 / 60
        print("Inner background glide d: a drag frame's update and draw, \(String(format: "%.2f", ms)) ms on average")
        // The ease settles about 0.4 s after the last move, and the clock's frames end there.
        // A busy CI Mac can draw the last of them late: waits (at most 3 s) until no frame came
        // for 0.3 s, then checks that none comes in 0.5 s.
        var waited = 0.0, last = rig.cache.frames
        while waited < 3 {
            try await Self.wait(0.3); waited += 0.3
            if rig.cache.frames == last { break }
            last = rig.cache.frames
        }
        #expect(waited < 3, "the clock still drew frames 3 s after the move")
        let before = rig.cache.frames
        try await Self.wait(0.5)
        let after = rig.cache.frames
        print("Inner background glide d: frames at rest \(before) then \(after), stopped within \(waited) s")
        #expect(after == before, "the background drew \(after - before) frames at rest")
        #expect(before > 10, "the clock drew only \(before) frames during the drag")
    }

    /// #1270: the background's clock (`InnerGlideSchedule`, at most 600 frames, 5 s) must count
    /// from the ease's start, not from when the screen appeared: with the screen open longer
    /// than 5 s, a move to another album must still reach that album's colour.
    @Test func aMoveMoreThanFiveSecondsAfterTheScreenOpensReachesTheNewColour() async throws {
        // Album 2's colour at rest, on a screen just opened.
        let fresh = Rig(Self.state(), art: InnerAlbumScreenSnapshotTests.art, ready: [1, 2])
        try await Self.rest(fresh, moved: fresh.go(2), "fresh album 2")
        let want = try #require(fresh.shown("e-fresh-2"))
        fresh.close()
        let rig = Rig(Self.state(), art: InnerAlbumScreenSnapshotTests.art, ready: [1, 2])
        defer { rig.close() }
        try await Self.rest(rig, moved: rig.go(1), "album 1")
        let first = try #require(rig.shown("e-rest-1"))
        try #require(Self.far(first, want) >= 20, "albums 1 and 2 too alike: \(first) \(want)")
        try await Self.wait(6)  // the screen stays open past 5 s
        try await Self.rest(rig, moved: rig.go(2), "album 2 after 6 s")
        let got = try #require(rig.shown("e-late-2"))
        print("Inner background glide e: album 1 \(first), album 2 fresh \(want), album 2 after 6 s \(got)")
        #expect(Self.far(got, want) <= 6, "6 s after the screen opened, the move to album 2 shows \(got), not \(want)")
    }

    /// #1270: SwiftUI does not draw a schedule's last entry, so the entry before it must already
    /// be at or after `until`.
    @Test func theScheduleEntryBeforeTheLastIsAtTheEnd() {
        let start = Date(timeIntervalSinceReferenceDate: 100)
        for span in [0.001, 1.0 / 120, 0.3838, 0.5, 2.0] {
            let until = start.addingTimeInterval(span)
            let entries = InnerGlideSchedule(until: until).entries(from: start, mode: .normal)
            #expect(entries.count >= 3 && entries.dropLast().last! >= until, "span \(span): \(entries.suffix(3))")
        }
    }

    /// #1270: the clock's last frame is drawn with the settled colour: after a move, a frame
    /// comes whose date is at or after the ease's settle time (`rest` fails if none comes in
    /// `looks` looks), and the ease is settled at that frame's date, so no frame after it is needed.
    @Test func theClocksLastFrameIsTheSettledOne() async throws {
        let rig = Rig(Self.state(), art: InnerAlbumScreenSnapshotTests.art, ready: [1, 2])
        defer { rig.close() }
        try await Self.rest(rig, moved: rig.go(1), "album 1")
        let moved = rig.go(2), start = CACurrentMediaTime()
        try await Self.rest(rig, moved: moved, "album 2")
        let ease = rig.cache.ease, last = rig.cache.lastFrameDate
        print("Inner background glide f: settled frame drawn \(String(format: "%.2f", CACurrentMediaTime() - start)) s after the move, "
            + "\(String(format: "%.3f", last - ease.settleTime)) s after the settle time")
        #expect(ease.since >= moved && last >= ease.settleTime && ease.settled(at: last))
    }

    /// #1270: the main thread held for 6 s right after the move, before the background draws it.
    /// The wait goes on until the colour is at rest. The rule before (5 s of clock time) gave up
    /// at its first look; its answer is only printed, as a slow first look can let it pass.
    @Test func aBusyMainThreadDoesNotEndTheWait() async throws {
        let free = Rig(Self.state(), art: InnerAlbumScreenSnapshotTests.art, ready: [1])
        try await Self.rest(free, moved: free.go(1), "album 1, main thread free")
        let want = try #require(free.shown("g-free-1"))
        free.close()
        let rig = Rig(Self.state(), art: InnerAlbumScreenSnapshotTests.art, ready: [1])
        defer { rig.close() }
        let moved = rig.go(1), start = CACurrentMediaTime()
        Self.holdMainThread(6)
        let before = try await Self.unrest(rig, moved: moved, clockFrom: start)
        print("Inner background glide g: main thread held 6 s; 5 s of clock time: \(before ?? "at rest")")
        try await Self.rest(rig, moved: moved, "album 1, main thread held")
        let got = try #require(rig.shown("g-held-1"))
        print("Inner background glide g: \(Self.looks) looks: at rest \(got), with the main thread free \(want)")
        #expect(Self.far(got, want) <= 6, "after a held main thread album 1 shows \(got), not \(want)")
    }

    /// #1270: the wait still ends, with its reason, for a background that never draws its
    /// colour at rest: the ease aims and settles, and no frame comes.
    @Test func aBackgroundThatNeverSettlesStillFails() async throws {
        let rig = Rig(Self.state(), art: InnerAlbumScreenSnapshotTests.art, ready: [1], shows: false)
        defer { rig.close() }
        rig.cache.aim(["applemusic:album:1": 1])
        let why = try await Self.unrest(rig, moved: nil)
        print("Inner background glide h: \(why ?? "at rest")")
        #expect(why?.hasPrefix("no settled frame drawn in \(Self.looks) looks") == true, "\(why ?? "at rest")")
    }
}
