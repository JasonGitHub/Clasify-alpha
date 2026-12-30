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

    /// B (#1247, 3.4 s, 3.7 s, 4.5 s, 5.9 s, 13.2 s of the recording): the neutral dark showed
    /// between albums. Album 3's cover is still loading; the others' pictures are ready. A drag
    /// over album 3 must keep the last ready colour, never the dark.

    /// C: a fast glide (0.34 of an album a frame) over albums whose pictures are ready: no frame
    /// at the dark, and no frame changes more than about a third of two neighbours' difference.

    /// The frame clock runs only while the colour moves: at rest after a move it draws no more
    /// frames. Also prints the background's draw cost per frame during a drag (#1248 is open on
    /// the same screen).

    /// #1270: the background's clock (`InnerGlideSchedule`, at most 600 frames, 5 s) must count
    /// from the ease's start, not from when the screen appeared: with the screen open longer
    /// than 5 s, a move to another album must still reach that album's colour.

    /// #1270: SwiftUI does not draw a schedule's last entry, so the entry before it must already
    /// be at or after `until`.

    /// #1270: the clock's last frame is drawn with the settled colour: after a move, a frame
    /// comes whose date is at or after the ease's settle time (`rest` fails if none comes in
    /// `looks` looks), and the ease is settled at that frame's date, so no frame after it is needed.

    /// #1270: the main thread held for 6 s right after the move, before the background draws it.
    /// The wait goes on until the colour is at rest. The rule before (5 s of clock time) gave up
    /// at its first look; its answer is only printed, as a slow first look can let it pass.

    /// #1270: the wait still ends, with its reason, for a background that never draws its
    /// colour at rest: the ease aims and settles, and no frame comes.
}
