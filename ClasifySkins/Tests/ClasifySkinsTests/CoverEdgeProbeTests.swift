import AppKit
import CoreGraphics
import Darwin
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-361 PROBE (not for merge): does a renderer we can run on CI show the hard pixel steps
/// on the tilted Now Playing cover's top edge, as Jason's iPhone does? Renders the cover as
/// `PocketNowPlaying.cover` builds it (flat layer, then `Tilt`) and a Cover Flow side cover
/// (`TurnY`), with `ImageRenderer` at 1x/2x/3x and in a real window (Core Animation composites
/// it), today and with a clear 1 pt border inside the layer (way A). Prints how many columns
/// along the top edge have an in-between pixel, and saves the pictures to `SNAPSHOT_DIR`.
@MainActor struct CoverEdgeProbeTests {
    static let ground = Color.white

    /// The Now Playing cover as built: cover over reflection, one flat layer, tilted.
    static func nowCover(_ m: PocketMeasures, image: CGImage, border: Bool) -> some View {
        let art = CoverArt(image: image, notesSize: 80)
        let side = m.nowCoverSide
        let group = VStack(spacing: 0) {
            art.frame(width: side, height: side).clipped()
            art.reflection(side: side, height: m.nowReflection, fade: m.nowReflectionFade)
        }
        return Group {
            if border {
                group.padding(1).drawingGroup().padding(-1).modifier(Tilt(perspective: m.nowTilt))
            } else {
                group.drawingGroup().modifier(Tilt(perspective: m.nowTilt))
            }
        }
    }

    /// A Cover Flow side cover (one step left of the middle), as `CoverFlowStrip.cover` + `TurnY`.
    static func flowCover(_ m: PocketMeasures, image: CGImage, border: Bool) -> some View {
        let art = CoverArt(image: image, notesSize: 51)
        let side = m.flowSide
        let p = CoverFlowStrip.pose(-1, measures: m)
        let group = VStack(spacing: 0) {
            art.frame(width: side, height: side).clipped()
                .overlay { Rectangle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5) }
            art.reflection(side: side, height: side * m.flowReflectionRatio, fade: m.flowReflectionFade)
        }
        .frame(width: side, height: side + side * m.flowReflectionRatio, alignment: .top)
        let turn = TurnY(angle: p.angle, scale: p.scale, side: side, perspective: m.flowPerspective)
        return Group {
            if border {
                group.padding(1).drawingGroup().padding(-1).modifier(turn)
            } else {
                group.drawingGroup().modifier(turn)
            }
        }
    }

    static func scene(_ content: some View, size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            ground
            content.offset(x: 40, y: 40)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// Columns where the top edge has at least one pixel between ground and cover (5%..95%),
    /// over columns where the edge is found at all. Cover is dark (luma < 60), ground white.
    static func edgeColumns(_ image: CGImage) -> (soft: Int, all: Int) {
        let w = image.width, h = image.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, 0) }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return (0, 0) }
        let p = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        func luma(_ x: Int, _ y: Int) -> Double {  // y from the top (CGContext memory is top row first)
            let i = (y * w + x) * 4
            return 0.299 * Double(p[i]) + 0.587 * Double(p[i + 1]) + 0.114 * Double(p[i + 2])
        }
        var soft = 0, all = 0
        for x in 0..<w {
            // From the top, the first pixel that is not ground.
            var y = 0
            while y < h, luma(x, y) > 250 { y += 1 }
            guard y < h else { continue }
            // Only where the cover's dark body follows within 3 px (the top edge, not the reflection).
            guard (y..<min(h, y + 4)).contains(where: { luma(x, $0) < 60 }) else { continue }
            all += 1
            if (y..<min(h, y + 3)).contains(where: { (60...243).contains(luma(x, $0)) }) { soft += 1 }
        }
        return (soft, all)
    }

    static func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("cla361-probe-\(name).png"))
    }

    /// `CGWindowListCreateImage` is deprecated since macOS 14 (warnings are errors here), and
    /// ScreenCaptureKit needs the screen recording permission. Looked up by name so the probe
    /// can read back its own window as Core Animation composited it.
    typealias WindowImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    static func windowImage(_ number: Int) -> CGImage? {
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        let f = unsafeBitCast(sym, to: WindowImage.self)
        // .null rect, .optionIncludingWindow (8), .boundsIgnoreFraming (1) | .bestResolution (8)
        return f(.null, 8, UInt32(number), 1 | 8)?.takeRetainedValue()
    }

    @Test func probe() throws {
        let image = try #require(PocketSnapshotTests.solidImage(red: 0.08, green: 0.08, blue: 0.1))
        let size = CGSize(width: 320, height: 330)
        let cases: [(String, PocketMeasures, Bool, Bool)] = [
            ("now-phone", .phone, false, false), ("now-phone-border", .phone, true, false),
            ("now-mac", PocketMeasures(), false, false), ("now-mac-border", PocketMeasures(), true, false),
            ("flow-phone", .phone, false, true), ("flow-phone-border", .phone, true, true),
        ]
        var lines: [String] = []
        for (name, m, border, flow) in cases {
            let view = flow ? AnyView(Self.flowCover(m, image: image, border: border)) : AnyView(Self.nowCover(m, image: image, border: border))
            for scale in [1.0, 2.0, 3.0] {
                let r = ImageRenderer(content: Self.scene(view, size: size))
                r.scale = scale
                let cg = try #require(r.cgImage)
                Self.save(cg, "\(name)-renderer-\(Int(scale))x")
                let e = Self.edgeColumns(cg)
                lines.append("renderer \(name) \(Int(scale))x: soft \(e.soft) of \(e.all) edge columns")
            }
            // A real window: Core Animation composites the tilted layer.
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: size), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: Self.scene(view, size: size))
            window.orderFrontRegardless()
            RunLoop.main.run(until: .now + 1.0)
            if let cg = Self.windowImage(window.windowNumber) {
                Self.save(cg, "\(name)-window-\(Int(window.backingScaleFactor))x")
                let e = Self.edgeColumns(cg)
                lines.append("window \(name) \(Int(window.backingScaleFactor))x (\(cg.width)x\(cg.height)): soft \(e.soft) of \(e.all) edge columns")
            } else {
                lines.append("window \(name): no image")
            }
            window.orderOut(nil)
            window.close()
        }
        print("CLA361PROBE\n" + lines.joined(separator: "\n"))
    }
}
