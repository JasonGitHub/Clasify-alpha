import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-363 (Jason, build 118: "I think the aliasing is in Cover Flow too"): a Cover Flow side
/// cover is one flat layer (#824) turned by `TurnY`; as with Now Playing (CLA-361), Core
/// Animation does not smooth the layer's own outline, so the turned cover's slanted top edge
/// showed hard pixel steps. `ImageRenderer` hides this, so these tests draw in a real window
/// (`CoverEdgeTests.shown`). CI's window is 1x; the readings scale to a 2x capture.
@MainActor struct CoverFlowEdgeTests {
    typealias Grey = CoverEdgeTests.Grey
    static let dark = CoverEdgeTests.dark, ground = CoverEdgeTests.ground
    static let size = CGSize(width: 300, height: 260)

    static func albums(_ n: Int) -> (albums: [Album], covers: [String: String]) {
        let albums = (0..<n).map { Album(id: "applemusic:album:\($0)", name: "Album \($0)", artist: "Artist") }
        return (albums, Dictionary(uniqueKeysWithValues: albums.map { ($0.id, "c\($0.id)") }))
    }

    /// The strip on white with every cover dark grey. `border` nil: as built; 0: the plain
    /// `drawingGroup` of #824.
    static func scene(_ m: PocketMeasures, count: Int, pos: Double, border: CGFloat? = nil) -> some View {
        let image = PocketSnapshotTests.solidImage(red: dark / 255, green: dark / 255, blue: dark / 255)
        let (albums, covers) = Self.albums(count)
        var strip = CoverFlowStrip(albums: albums, covers: covers, pos: pos, part: .covers)
        if let border { strip.edgeBorder = border }
        return ZStack(alignment: .topLeading) {
            Color.white
            strip
        }
        .environment(\.artwork, Artwork { _ in image })
        .environment(\.pocketMeasures, m)
    }

    /// The window point of the cover's point (`x`, `y`) after `TurnY` at pose `p`.
    static func project(_ x: CGFloat, _ y: CGFloat, _ p: CoverFlowStrip.Pose, _ m: PocketMeasures) -> CGPoint {
        let t = TurnY.matrix(angle: p.angle, scale: p.scale, side: m.flowSide, perspective: m.flowPerspective)
        let w = x * t.m14 + y * t.m24 + t.m44
        let left = Pocket.screenWidth / 2 + p.x - m.flowSide / 2
        return CGPoint(x: left + (x * t.m11 + y * t.m21 + t.m41) / w, y: m.flowTop + (x * t.m12 + y * t.m22 + t.m42) / w)
    }

    /// A lone side cover's top edge: the covered height above its body in each pixel column, then
    /// how far each column's step is from the edge's mean slope. A stair steps by whole pixels
    /// (0, 0, 1, ...), so it is off the slope by about half a pixel or more; a smooth edge
    /// follows the slope.
    static func edgeOff(_ g: Grey, _ p: CoverFlowStrip.Pose, _ m: PocketMeasures, scale: Double) -> [Double] {
        let a = project(0, 0, p, m), b = project(m.flowSide, 0, p, m)
        let x0 = Int((min(a.x, b.x) + 3) * scale), x1 = Int((max(a.x, b.x) - 3) * scale)
        let top = Int((min(a.y, b.y) - 3) * scale), bottom = Int((max(a.y, b.y) + 6) * scale)
        var heights: [Double] = []
        for x in x0..<x1 {
            var covered = 0.0
            for y in top..<bottom { covered += min(1, max(0, (ground - g[x, y]) / (ground - dark))) }
            heights.append(covered)
        }
        let steps = zip(heights.dropFirst(), heights).map { $0 - $1 }
        let mean = steps.reduce(0, +) / Double(max(steps.count, 1))
        return steps.map { abs($0 - mean) }
    }

    /// The scene in a window; also to `SNAPSHOT_DIR` as `cla363-<what>-window.png`.
    static func saved(_ view: some View, _ what: String) throws -> CGImage {
        let image = try #require(CoverEdgeTests.shown(view, size: size), "\(what): no window picture")
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("cla363-\(what)-window.png"))
        }
        return image
    }

    static let sizes = [("phone", PocketMeasures.phone), ("mac", PocketMeasures())]

    @Test func theSideCoversTopEdgeIsSmooth() throws {
        for (name, m) in Self.sizes {
            // One album alone, one place left (pos 1) or right (pos -1) of the middle.
            for (side, pos) in [("left", 1.0), ("right", -1.0)] {
                let image = try #require(CoverEdgeTests.shown(Self.scene(m, count: 1, pos: pos), size: Self.size), "\(name) \(side): no picture")
                let p = CoverFlowStrip.pose(-pos, measures: m)
                let off = Self.edgeOff(Grey(image), p, m, scale: CoverEdgeTests.scale(image, Self.size))
                #expect(off.count > 10, "\(name) \(side): \(off.count) columns")
                // #971 / CLA-361: a stair is off by about 0.5, a smooth edge by under 0.1.
                #expect(CoverEdgeTests.p95(off) < 0.25, "\(name) \(side): top edge off its slope p95 \(CoverEdgeTests.p95(off)), max \(off.max() ?? 0)")
            }
        }
    }

    /// Away from the outlines nothing changes (the covers, their reflections and the seam between
    /// them, #824), resting and mid-spin; and the middle cover, whose edges are straight, is the
    /// same to the pixel, edges too, so the flight to Now Playing (which starts from it) starts
    /// with no jump.
    @Test func onlyTheTurnedOutlinesChange() throws {
        for (name, m) in Self.sizes {
            for pos in [6.0, 6.4] {
                let now = Grey(try Self.saved(Self.scene(m, count: 13, pos: pos), "\(name)-strip-\(pos)-after"))
                let old = Grey(try Self.saved(Self.scene(m, count: 13, pos: pos, border: 0), "\(name)-strip-\(pos)-before"))
                let scale = Double(now.width) / Self.size.width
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
                #expect(inside > 20_000, "\(name) \(pos): \(inside) pixels away from edges")
                #expect(worst <= 2, "\(name) \(pos): a pixel away from the outlines changed by \(worst)")
                guard pos == 6 else { continue }
                // The middle cover alone (side covers peek out above and below it, and their
                // outlines do change) and its reflection, 2 points around: every pixel.
                let one = Grey(try Self.saved(Self.scene(m, count: 1, pos: 0), "\(name)-middle-after"))
                let oneOld = Grey(try Self.saved(Self.scene(m, count: 1, pos: 0, border: 0), "\(name)-middle-before"))
                let left = Pocket.screenWidth / 2 - m.flowSide / 2
                var middle = 0.0
                for y in Int((m.flowTop - 2) * scale)..<Int((m.flowTop + m.flowSide * (1 + m.flowReflectionRatio) + 2) * scale) {
                    for x in Int((left - 2) * scale)..<Int((left + m.flowSide + 2) * scale) { middle = max(middle, abs(one[x, y] - oneOld[x, y])) }
                }
                #expect(middle <= 2, "\(name): the middle cover changed by \(middle)")
            }
        }
    }

    /// The cost: still one flat layer per cover (the same count of offscreen passes); its
    /// texture is 2 points taller. A spin of 40 steps through 13 covers drawn both ways, in
    /// turns, printed for the PR (median ms per frame). Not a pass/fail limit: CI's Macs vary.
    @Test func spinTiming() throws {
        for (name, m) in Self.sizes {
            var times: [CGFloat: [Double]] = [0: [], FlatTilt.border: []]
            for step in 0..<40 {
                for border in [0, FlatTilt.border] {
                    let renderer = ImageRenderer(content: Self.scene(m, count: 13, pos: 3 + Double(step) * 0.17, border: border)
                        .frame(width: Self.size.width, height: Self.size.height))
                    renderer.scale = 3
                    let start = ContinuousClock.now
                    _ = renderer.cgImage
                    let d = ContinuousClock.now - start
                    times[border, default: []].append(Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000)
                }
            }
            func median(_ v: [Double]) -> Double { v.sorted()[v.count / 2] }
            let old = median(times[0] ?? [0]), new = median(times[FlatTilt.border] ?? [0])
            print("CLA-363 spin timing \(name): plain drawingGroup \(String(format: "%.2f", old)) ms, with border \(String(format: "%.2f", new)) ms per frame (median of 40, 13 covers, 3x)")
            #expect(new > 0 && old > 0)
        }
    }

    /// Real-size pictures for the MATCH: the whole phone on Cover Flow in a window (1x), SE and Pro
    /// Max, White and Blue, with covers and empty covers, to `SNAPSHOT_DIR` as
    /// `cla363-<phone>-<glass>-<cover|none>-window-1x.png`. Taken before and after the fix.
    @Test func phonePicturesInAWindow() throws {
        let cover = try #require(PocketSnapshotTests.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let snapshots = PocketSnapshotTests()
        for phone in PocketSnapshotTests.phones where phone.name != "16" {
            for glass in [ScreenGlass.white, .blue] {
                for (coverName, art) in [("cover", Artwork { _ in cover }), ("none", Artwork.none)] {
                    var s = snapshots.flowLibrary()
                    s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
                    s.top.sel = 2  // two covers on each side
                    s.screenGlass = glass
                    let skin = PocketSkin(state: s, interactive: false, phone: true)
                        .environment(\.phoneSafeArea, phone.safe)
                        .environment(\.artwork, art)
                        .environment(\.animationTime, 1)
                    let image = try #require(CoverEdgeTests.shown(skin, size: phone.size), "\(phone.name): no window picture")
                    guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
                          let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { continue }
                    try png.write(to: URL(fileURLWithPath: dir)
                        .appendingPathComponent("cla363-\(phone.name)-\(glass)-\(coverName)-window-1x.png"))
                }
            }
        }
    }
}
