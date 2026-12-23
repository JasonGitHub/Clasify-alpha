import AppKit
import ClasifyCore
import CoreGraphics
import Darwin
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-361 (Jason 15:34 JST 12-17, build 116): the tilted Now Playing cover showed hard pixel
/// steps along its slanted top edge. Its cover and reflection are one flat layer (#824), tilted
/// once; the layer's outline gets no antialiasing from Core Animation, so with the art opaque to
/// the layer's edge, each edge pixel was all cover or all background.
///
/// `ImageRenderer` does not show this (it smooths the outline itself, probe #971), so these
/// tests draw in a real window, which Core Animation composites as on the phone, and read the
/// window back. CI's window is 1x.
@MainActor struct CoverEdgeTests {
    /// The window's picture as Core Animation composited it. `CGWindowListCreateImage` is
    /// deprecated since macOS 14 (warnings are errors here) and ScreenCaptureKit needs the screen
    /// recording permission; for its own window a process needs none, so it is looked up by name.
    typealias WindowImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    static func shown(_ view: some View, size: CGSize) -> CGImage? {
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view.frame(width: size.width, height: size.height, alignment: .topLeading))
        window.orderFrontRegardless()
        RunLoop.main.run(until: .now + 1.0)
        defer { window.orderOut(nil); window.close() }
        // A still read stays at the normal level, under the motion windows (`TestWindow`).
        print("TestWindow still read \(Int(size.width))x\(Int(size.height)): shown \(TestWindow.shown(window) ? 1 : 0)")
        return windowImage(window)
    }

    /// A window's picture as Core Animation shows it now (an animation part way through too).
    static func windowImage(_ window: NSWindow) -> CGImage? {
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        let image = unsafeBitCast(sym, to: WindowImage.self)
        // `.null`: the window's own bounds. 8 = `.optionIncludingWindow`; 1 | 8 = `.boundsIgnoreFraming` | `.bestResolution`.
        return image(.null, 8, UInt32(window.windowNumber), 1 | 8)?.takeRetainedValue()
    }

    /// Grey levels (0...255), top row first.
    struct Grey {
        let width: Int, height: Int, values: [Double]
        init(_ image: CGImage) {
            width = image.width; height = image.height
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            let ctx = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            values = stride(from: 0, to: bytes.count, by: 4).map {
                0.299 * Double(bytes[$0]) + 0.587 * Double(bytes[$0 + 1]) + 0.114 * Double(bytes[$0 + 2])
            }
        }
        subscript(x: Int, y: Int) -> Double { values[y * width + x] }
    }

    static let dark = 30.0, ground = 255.0
    /// Where the scene puts the cover's top left.
    static let origin = CGPoint(x: 40, y: 40)

    /// The cover as Now Playing draws it, through `FlatTilt`, or as #824 built it (`old`).
    /// `dim`: `AppState.screenDim`; below 1, the Brightness setting's `ScreenDim` lies over it (CLA-360).
    static func scene(_ m: PocketMeasures, old: Bool = false, dim: Double = 1) -> some View {
        let image = PocketSnapshotTests.solidImage(red: dark / 255, green: dark / 255, blue: dark / 255)
        let art = CoverArt(image: image, notesSize: 80)
        let side = m.nowCoverSide
        let group = VStack(spacing: 0) {
            art.frame(width: side, height: side).clipped()
            art.reflection(side: side, height: m.nowReflection, fade: m.nowReflectionFade)
        }
        return ZStack(alignment: .topLeading) {
            Color.white
            Group {
                if old {
                    group.drawingGroup().modifier(Tilt(perspective: m.nowTilt))
                } else {
                    group.modifier(FlatTilt(perspective: m.nowTilt))
                }
            }
            .offset(x: origin.x, y: origin.y)
        }
        .overlay { ScreenDim(dim: dim) }
    }

    /// The top edge's height in each column, from how much of the column above the cover's body
    /// is covered; then the change from each column to the next. A stair: 0, 0, ..., 1. A smooth
    /// edge: about the slope (0.07) in every column. `scale`: the picture's pixels per point (CI's
    /// window is 1x; a Retina Mac gives 2x), so the edge is read in pixels; `dim` scales both greys.
    static func edgeSteps(_ g: Grey, m: PocketMeasures, scale: Double, dim: Double = 1) -> [Double] {
        let side = Double(m.nowCoverSide)
        // The tilted top edge runs from x 0 to 1.164835 side / (1 + p side); keep 3 points off each end.
        let right = 1.164835 * side / (1 + Double(m.nowTilt) * side)
        let x0 = Int((origin.x + 3) * scale), x1 = Int((origin.x + right - 3) * scale)
        let top = Int((origin.y - 2) * scale), bottom = Int((origin.y + 16) * scale)  // the edge drops 0.082 side at most
        let light = ground * dim, ink = dark * dim
        var heights: [Double] = []
        for x in x0..<x1 {
            var covered = 0.0
            for y in top..<bottom { covered += min(1, max(0, (light - g[x, y]) / (light - ink))) }
            heights.append(covered)
        }
        return zip(heights.dropFirst(), heights).map { abs($0 - $1) }
    }

    /// The picture's pixels per point.
    static func scale(_ image: CGImage, _ size: CGSize) -> Double { Double(image.width) / size.width }

    static func p95(_ v: [Double]) -> Double { v.sorted()[Int(Double(v.count - 1) * 0.95)] }

    @Test func theTiltedCoversTopEdgeIsSmooth() throws {
        for (name, m) in [("phone", PocketMeasures.phone), ("mac", PocketMeasures())] {
            let size = CGSize(width: 260, height: 300)
            let image = try #require(Self.shown(Self.scene(m), size: size), "\(name): no window picture")
            let steps = Self.edgeSteps(Grey(image), m: m, scale: Self.scale(image, size))
            // #971: the stair measured 0.53 (phone), a smooth edge 0.08.
            #expect(Self.p95(steps) < 0.25, "\(name): top edge steps p95 \(Self.p95(steps)), max \(steps.max() ?? 0)")
        }
    }

    /// CLA-360: with Brightness at 50 the dim layer lies over the cover. The top edge stays
    /// smooth, and no pixel along it is lighter than the dimmed ground (no light fringe).
    @Test func theEdgeStaysSmoothUnderTheBrightnessDim() throws {
        var s = AppState()
        s.brightness = 50
        let dim = s.screenDim
        for (name, m) in [("phone", PocketMeasures.phone), ("mac", PocketMeasures())] {
            let size = CGSize(width: 260, height: 300)
            let image = try #require(Self.shown(Self.scene(m, dim: dim), size: size), "\(name): no window picture")
            let g = Grey(image), scale = Self.scale(image, size)
            let steps = Self.edgeSteps(g, m: m, scale: scale, dim: dim)
            #expect(Self.p95(steps) < 0.25, "\(name): top edge steps p95 \(Self.p95(steps)) at dim \(dim)")
            var lightest = 0.0
            for y in Int((Self.origin.y - 2) * scale)..<Int((Self.origin.y + 16) * scale) {
                for x in Int((Self.origin.x + 3) * scale)..<Int((Self.origin.x + 150) * scale) { lightest = max(lightest, g[x, y]) }
            }
            #expect(lightest <= Self.ground * dim + 2, "\(name): an edge pixel at \(lightest), dimmed ground \(Self.ground * dim)")
        }
    }

    /// Only the outline changes: every pixel that is more than 1 pixel away from it (its 3 x 3
    /// neighbours all alike in #824's build) is the same as in #824's build.
    @Test func onlyTheOutlinesPixelsChange() throws {
        for (name, m) in [("phone", PocketMeasures.phone), ("mac", PocketMeasures())] {
            let size = CGSize(width: 260, height: 300)
            let now = Grey(try #require(Self.shown(Self.scene(m), size: size)))
            let old = Grey(try #require(Self.shown(Self.scene(m, old: true), size: size)))
            var inside = 0, worst = 0.0
            for y in 1..<(old.height - 1) {
                for x in 1..<(old.width - 1) {
                    var lo = 255.0, hi = 0.0
                    for dy in -1...1 { for dx in -1...1 { let v = old[x + dx, y + dy]; lo = min(lo, v); hi = max(hi, v) } }
                    guard hi - lo < 2 else { continue }
                    inside += 1
                    worst = max(worst, abs(now[x, y] - old[x, y]))
                }
            }
            #expect(inside > 20_000, "\(name): \(inside) pixels away from edges")
            #expect(worst <= 2, "\(name): a pixel away from the outline changed by \(worst)")
        }
    }

    /// Real-size pictures for the MATCH: the whole phone in a window (1x, Core Animation), SE and
    /// Pro Max, White and Blue, with a cover and with none, and White with a cover at Brightness
    /// 50, to `SNAPSHOT_DIR` as `cla361-<phone>-<glass>-<cover>[-dim50]-window-1x.png`. Taken before and after the fix.
    @Test func phonePicturesInAWindow() throws {
        let cover = try #require(PocketSnapshotTests.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let snapshots = PocketSnapshotTests()
        for phone in PocketSnapshotTests.phones where phone.name != "16" {
            // The last case: Brightness at 50 (CLA-360), White, with a cover.
            let art = Artwork { _ in cover }
            var cases: [(glass: ScreenGlass, cover: String, art: Artwork, level: Int)] = []
            for glass in [ScreenGlass.white, .blue] { cases += [(glass, "cover", art, 100), (glass, "none", Artwork.none, 100)] }
            cases.append((.white, "cover", art, 50))
            for (glass, coverName, art, level) in cases {
                var s = snapshots.phoneLibrary()
                s.stack = [Frame(screen: .main), Frame(screen: .now)]
                s.screenGlass = glass
                s.brightness = level
                let skin = PocketSkin(state: s, interactive: false, phone: true)
                    .environment(\.phoneSafeArea, phone.safe)
                    .environment(\.artwork, art)
                    .environment(\.animationTime, 1)
                let image = try #require(Self.shown(skin, size: phone.size), "\(phone.name): no window picture")
                guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
                      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { continue }
                try png.write(to: URL(fileURLWithPath: dir)
                    .appendingPathComponent("cla361-\(phone.name)-\(glass)-\(coverName)\(level < 100 ? "-dim\(level)" : "")-window-1x.png"))
            }
        }
    }
}
