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


    /// Away from the outlines nothing changes (the covers, their reflections and the seam between
    /// them, #824), resting and mid-spin; and the middle cover, whose edges are straight, is the
    /// same to the pixel, edges too, so the flight to Now Playing (which starts from it) starts
    /// with no jump.

    /// The cost: still one flat layer per cover (the same count of offscreen passes); its
    /// texture is 2 points taller. A spin of 40 steps through 13 covers drawn both ways, in
    /// turns, printed for the PR (median ms per frame). Not a pass/fail limit: CI's Macs vary.

    /// Real-size pictures for the MATCH: the whole phone on Cover Flow in a window (1x), SE and Pro
    /// Max, White and Dark, with covers and empty covers, to `SNAPSHOT_DIR` as
    /// `cla363-<phone>-<glass>-<cover|none>-window-1x.png`. Taken before and after the fix.
}
