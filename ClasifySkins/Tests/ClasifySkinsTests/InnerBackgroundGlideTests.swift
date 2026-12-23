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
/// first album, then move its place as a fast glide does (about 3 frames per album, 60 a
/// second), and read the colour Core Animation shows at one point of the background each frame.
@MainActor @Suite(.serialized) struct InnerBackgroundGlideTests {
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

        init(_ state: AppState, art: Artwork) {
            window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: InnerBackgroundGlideTests.size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: Scene(model: model, state: state, cache: cache, art: art))
            window.orderFrontRegardless()
        }

        func close() {
            window.orderOut(nil)
            window.close()
        }

        /// The colour shown at `point` now, 0...255.
        func shown() -> (r: Int, g: Int, b: Int)? {
            guard let image = CoverEdgeTests.windowImage(window) else { return nil }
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
            let cx = Int(InnerBackgroundGlideTests.point.x * k), cy = Int(InnerBackgroundGlideTests.point.y * k)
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

    static func wait(_ seconds: Double) async throws { try await BrightnessFadeTests.wait(seconds) }

    static func far(_ a: (r: Int, g: Int, b: Int), _ b: (r: Int, g: Int, b: Int)) -> Int {
        abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b)
    }

    @Test func aFastGlideFadesFromAlbumToAlbumWithNoCutToTheDark() async throws {
        // The neutral dark at the point: the same view with no covers in memory.
        let bare = Rig(Self.state(), art: Artwork { _ in nil })
        try await Self.wait(0.5)
        let base = try #require(bare.shown(), "no window picture")
        bare.close()

        let rig = Rig(Self.state(), art: InnerAlbumScreenSnapshotTests.art)
        defer { rig.close() }
        // At rest on the first album until its picture shows (at most 5 s), then 1.5 s more: the
        // screen has had time to get ready for a swipe.
        var waited = 0.0
        while rig.cache.made.isEmpty && waited < 5 { try await Self.wait(0.1); waited += 0.1 }
        try await Self.wait(1.5)
        print("Inner background glide: made at rest \(rig.cache.made.keys.sorted())")

        // The glide: 0.34 of an album each frame, from album 0 to album 6.
        var frames: [(place: Double, color: (r: Int, g: Int, b: Int))] = []
        var place = 0.0
        while place < 6 {
            place = min(place + 0.34, 6)
            rig.model.place = place
            try await Self.wait(1.0 / 60)
            if let c = rig.shown() { frames.append((place, c)) }
        }
        let dark = frames.enumerated().filter { Self.far($0.element.color, base) <= 6 }.map(\.offset)
        let steps = zip(frames.dropFirst(), frames).map { Self.far($0.color, $1.color) }
        print("Inner background glide: base \(base); colours \(frames.map { "\(String(format: "%.2f", $0.place)) \($0.color)" })")
        print("Inner background glide: steps \(steps); frames at the dark \(dark)")
        #expect(dark.isEmpty, "the background cut to the neutral dark at frames \(dark) of \(frames.count)")
        // A 0.34 step of the fade between two album pictures, with room: no hard cut.
        let most = steps.max() ?? 0
        #expect(most <= 30, "the background jumped \(most) in one frame (steps \(steps))")
    }
}
