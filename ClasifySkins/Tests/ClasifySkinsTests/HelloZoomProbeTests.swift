import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// PROBE, not for main (Jason 11:31 JST 12-18, build 126: "The hello also seems non retina?").
/// The first-run Hello word is a stack of `.blur` layers at base size; the camera then scales it
/// up (`scaleEffect`, about 2.9x at the closest zoom) inside the phone's LCD scale (1.304). This
/// measures, in a real window (Core Animation composites as on the phone; CI's window is 1x), how
/// wide the stroke's top edge is (10 % to 90 % dark) for: the built way, the same stroke with no
/// blur, the word's camera put into the path (way a), and a Canvas with the camera transform (way b).
/// On the phone every number is 3x (its window is 3x).
@MainActor struct HelloZoomProbeTests {
    static let unit = Hello.unit
    static let lcd: CGFloat = 1.304
    /// The camera's closest zoom: `FirstHello.zoom` x (1 + 1.35), at t 0.85 s.
    static let camera: CGFloat = FirstHello.zoom * 2.35
    static let ink = Color(red: 27 / 255, green: 31 / 255, blue: 36 / 255)
    static let size = CGSize(width: 300, height: 160)
    /// The core stroke of the word (`layer(rainbow, width: 11, blur: 0.35)`), in a straight line.
    static let width = 11 * unit, blur = 0.35 * unit
    static let y: CGFloat = 20

    static func line(_ k: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 10 * k, y: y * k))
            p.addLine(to: CGPoint(x: 70 * k, y: y * k))
        }
    }

    /// Built: the blurred shape at base size, then the camera's and the LCD's `scaleEffect`.
    static var built: some View {
        line(1).stroke(ink, style: StrokeStyle(lineWidth: width, lineCap: .round)).blur(radius: blur)
            .frame(width: 100, height: 60, alignment: .topLeading)
            .scaleEffect(camera, anchor: .topLeading).scaleEffect(lcd, anchor: .topLeading)
    }

    /// The same, with no blur.
    static var sharpShape: some View {
        line(1).stroke(ink, style: StrokeStyle(lineWidth: width, lineCap: .round))
            .frame(width: 100, height: 60, alignment: .topLeading)
            .scaleEffect(camera, anchor: .topLeading).scaleEffect(lcd, anchor: .topLeading)
    }

    /// Way a: the camera goes into the path, the stroke width and the blur; the LCD scale stays.
    static var wayA: some View {
        line(camera).stroke(ink, style: StrokeStyle(lineWidth: width * camera, lineCap: .round)).blur(radius: blur * camera)
            .frame(width: 100 * camera, height: 60 * camera, alignment: .topLeading)
            .scaleEffect(lcd, anchor: .topLeading)
    }

    /// Way b: a Canvas with the camera transform, blurred in the Canvas; the LCD scale stays.
    static var wayB: some View {
        Canvas { context, _ in
            context.scaleBy(x: camera, y: camera)
            context.addFilter(.blur(radius: blur))
            context.stroke(line(1), with: .color(ink), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
        .frame(width: size.width / lcd, height: size.height / lcd)
        .scaleEffect(lcd, anchor: .topLeading)
    }

    /// Everything at its final size: no scale anywhere (what a sharp edge is).
    static var reference: some View {
        let k = camera * lcd
        return line(k).stroke(ink, style: StrokeStyle(lineWidth: width * k, lineCap: .round)).blur(radius: blur * k)
    }

    /// The top edge's width in pixels, from 10 % to 90 % dark, in the middle column.
    static func edge(_ image: CGImage) -> Double {
        let g = CoverEdgeTests.Grey(image)
        let x = g.width / 2
        let column = (0..<g.height).map { g[x, $0] }
        let dark = column.min() ?? 0, light = 255.0
        let share = column.map { (light - $0) / max(1, light - dark) }
        func cross(_ level: Double) -> Double {
            for y in 1..<share.count where share[y] >= level && share[y - 1] < level {
                return Double(y - 1) + (level - share[y - 1]) / max(1e-9, share[y] - share[y - 1])
            }
            return .nan
        }
        return cross(0.9) - cross(0.1)
    }

    static func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let url = URL(fileURLWithPath: dir).appendingPathComponent("hello-zoom-probe").appendingPathComponent(name)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
    }

    @Test func theZoomedHelloEdgeIsAsSharpAsTheReference() throws {
        let scenes: [(String, AnyView)] = [("built", AnyView(Self.built)), ("no-blur", AnyView(Self.sharpShape)),
                                           ("way-a", AnyView(Self.wayA)), ("way-b", AnyView(Self.wayB)),
                                           ("reference", AnyView(Self.reference))]
        var widths: [String: Double] = [:]
        var lines: [String] = []
        for (name, view) in scenes {
            let scene = ZStack(alignment: .topLeading) { Color.white; view }
            let image = try #require(CoverEdgeTests.shown(scene, size: Self.size), "\(name): no window picture")
            Self.save(image, "\(name).png")
            let scale = CoverEdgeTests.scale(image, Self.size)
            let w = Self.edge(image) / scale  // in points of the window (= pixels at 1x)
            widths[name] = w
            lines.append("\(name): edge \(String(format: "%.2f", w)) pt (x3 on the phone = \(String(format: "%.1f", w * 3)) px)")
        }
        let report = lines.joined(separator: "\n")
        print("HELLO ZOOM PROBE\n" + report)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try? report.write(toFile: dir + "/hello-zoom-probe/edges.txt", atomically: true, encoding: .utf8)
        }
        let reference = try #require(widths["reference"]), built = try #require(widths["built"])
        #expect(built <= reference * 1.5 + 0.5, "\(report)")
    }

    /// The real Hello at the closest zoom inside the LCD scale, for the eye (the silk is a Canvas).
    @Test func theRealHelloAtTheClosestZoom() throws {
        let h = PocketMeasures.phone.screenHeight
        let view = FirstHelloView(helloAt: 0)
            .environment(\.pocketMeasures, .phone)
            .environment(\.animationTime, 0.85)
            .frame(width: Pocket.screenWidth, height: h)
            .scaleEffect(Self.lcd, anchor: .topLeading)
        let size = CGSize(width: Pocket.screenWidth * Self.lcd, height: h * Self.lcd)
        let image = try #require(CoverEdgeTests.shown(view, size: size))
        Self.save(image, "hello-0.85s.png")
    }
}
