import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// iPhone Dark Mode, plan PR 4 (Jason's build OK 20:59 JST 12-26): Cover Flow, the song panel and
/// About in `PocketPalette`'s colors. Pictures for Designer 3's MATCH, Dark next to White, at 3x on
/// the Pro Max and the SE: `dark-flow-<phone>-<screen>-<look>@3x.png`. The covers are plain colors.
extension PocketSnapshotTests {
    static let darkFlowCovers: [(CGFloat, CGFloat, CGFloat)] = [
        (0.75, 0.3, 0.25), (0.2, 0.45, 0.6), (0.85, 0.65, 0.25), (0.3, 0.5, 0.35), (0.1, 0.1, 0.13), (0.55, 0.35, 0.6), (0.8, 0.5, 0.4),
    ]
    static var darkFlowArt: Artwork {
        let images = darkFlowCovers.map { solidImage(red: $0.0, green: $0.1, blue: $0.2) }
        return Artwork { id in
            guard id.hasPrefix("e"), let i = Int(id.dropFirst()), images.indices.contains(i) else { return nil }
            return images[i]
        }
    }

    /// The whole phone at 3x with the palette of `look`, as `PocketScreen` gets it in the app.
    func darkFlowShot(_ state: AppState, _ phone: Phone, _ name: String, _ look: ScreenGlass, time: Double = 1) throws -> NSBitmapImageRep {
        var s = state
        s.phoneLook = look
        let skin = PocketSkin(state: s, interactive: false, phone: true)
            .environment(\.pocketPalette, .set(look))
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, Self.darkFlowArt)
            .environment(\.animationTime, time)
            .environment(\.aboutBarReady, true)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 3
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            let file = "dark-flow-\(phone.name)-\(name)-\(look.rawValue.lowercased())@3x.png"
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(file))
        }
        return bitmap
    }

    /// The color at (x, y) screen units from the screen's top left, 0...255.
    func darkFlowColor(_ b: NSBitmapImageRep, _ phone: Phone, _ x: CGFloat, _ y: CGFloat) -> [Int] {
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let at = CGRect(x: Int((look.screen.minX + x * look.scale) * 3), y: Int((look.screen.minY + y * look.scale) * 3), width: 1, height: 1)
        // Drawn into an sRGB pixel: `colorAt` shifts the dark greys (29 read as 39), the PNG does not.
        guard let pixel = b.cgImage?.cropping(to: at), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [-1, -1, -1] }
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let data = context.data else { return [-1, -1, -1] }
        return (0..<3).map { Int(data.load(fromByteOffset: $0, as: UInt8.self)) }
    }


    /// #1460: the time when each pose stands whole and still, with About opened at 0, and a point
    /// (pixels of the 440 px picture) in the middle of a gap in the headband.
    static let cappyPoses: [(pose: AboutPose, time: Double, gap: (x: Int, y: Int))] = [
        (.wave, 0.5, (245, 32)), (.stand, 2, (244, 31)), (.think, 6, (244, 31)), (.boba, 12, (243, 31)), (.sleep, 24.5, (153, 193)),
    ]

    /// #1460: Dark draws the dark picture of each pose, and White the picture it always had. The
    /// ground is black, so the old picture's white gap shows, and the dark one's clear gap does not.
    /// Pictures for the MATCH: `dark-flow-<phone>-cappy-<pose>-<look>@3x.png`.

    /// White and the Mac draw the values that the views had before the palette.

    /// Dark: a cover that flies or turns keeps its light edge the whole way, from the strip's
    /// 0.5 pt to Now Playing's 0.6 pt. White draws no light edge, as built.
}

/// Plan section 2: no light frame in Dark on the Cover Flow moves and on the push to About, and
/// Auto's change shows in one frame. The phone's `PocketScreen` in a real window, read while it moves.
@MainActor @Suite(.serialized, .windowTurn) struct DarkFlowMoveTests {
    final class Model: ObservableObject {
        @Published var state: AppState
        init(_ state: AppState) { self.state = state }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let driver: MoveDriver
        var body: some View {
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketPalette, .set(model.state.phoneLook))  // one update: palette and glass
                .environment(\.pocketMeasures, .phone)
                .environment(\.moveDriver, driver)
                .environment(\.artwork, DarkFlowMoveTests.art)
                .environment(\.reduceMotionOverride, false)
                .frame(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight, alignment: .topLeading)
                .clipped()
        }
    }

    /// Every cover is one middle red, so no cover counts as white glass or as dark glass.
    static let art: Artwork = {
        let red = PocketSnapshotTests.solidImage(red: 0.7, green: 0.25, blue: 0.2)
        return Artwork { _ in red }
    }()

    /// The part of the screen under the title bar that is as light as the White glass, 0 to 1, and
    /// its mean level (0...255).
    static func read(_ image: CGImage) -> (white: Double, mean: Double) {
        let g = CoverEdgeTests.Grey(image)
        let top = Int(20 * Double(g.height) / Double(PocketMeasures.phone.screenHeight))
        let under = g.values[(top * g.width)...]
        return (Double(under.filter { $0 > 225 }.count) / Double(under.count), under.reduce(0, +) / Double(under.count))
    }

    @MainActor final class Rig {
        let model: Model
        let driver = MoveDriver()
        let window: NSWindow
        let reads = TestWindow.Reads()

        init(_ state: AppState) {
            model = Model(state)
            let size = CGSize(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight)
            window = TestWindow.open(size: size, Scene(model: model, driver: driver))
        }

        func close() {
            reads.print("dark flow")
            window.orderOut(nil)
            window.close()
        }

        /// Every window read in `seconds`, with the move clock ticking.
        func run(_ seconds: Double) async throws -> [(white: Double, mean: Double)] {
            let end = CACurrentMediaTime() + seconds
            var got: [(white: Double, mean: Double)] = []
            while CACurrentMediaTime() < end || got.count < 4 {
                driver.tick(at: CACurrentMediaTime())
                try await BrightnessFadeTests.wait(1.0 / 60)
                reads.record(window)
                got.append(DarkFlowMoveTests.read(try #require(CoverEdgeTests.windowImage(window), "no window picture")))
            }
            return got
        }
    }

    static let album = "applemusic:album:2"

    /// The screens of a path, over a library with an album that plays, so its cover flies.
    static func at(_ screens: [Screen], _ look: ScreenGlass) -> AppState {
        var s = PocketSnapshotTests().ownCoverLanded()
        s.phoneLook = look
        s.stack = frames(screens)
        return s
    }

    static func frames(_ screens: [Screen]) -> [Frame] {
        screens.map { screen in
            var frame = Frame(screen: screen)
            if screen == .coverFlow { frame.sel = 2 }
            return frame
        }
    }

    /// The path of the test: each step's screens.
    static let path: [(name: String, screens: [Screen])] = [
        ("doors open", [.main, .coverFlow]), ("panel opens", [.main, .coverFlow, .albumPanel(album: album)]),
        ("panel flies", [.main, .coverFlow, .albumPanel(album: album), .now]),
        ("flies back", [.main, .coverFlow, .albumPanel(album: album)]), ("panel closes", [.main, .coverFlow]),
        ("cover flies", [.main, .coverFlow, .now]), ("cover flies back", [.main, .coverFlow]), ("doors close", [.main]),
        ("push Settings", [.main, .settings]), ("push About", [.main, .settings, .about]), ("pop About", [.main, .settings]),
    ]

    /// The most and the least white glass read on the path, after the first screen has drawn.
    static func walk(_ look: ScreenGlass) async throws -> [(name: String, most: Double, least: Double)] {
        let rig = Rig(at([.main], look))
        defer { rig.close() }
        _ = try await rig.run(0.6)
        var got: [(name: String, most: Double, least: Double)] = []
        for step in path {
            var next = ReduceMotionOffMoveTests.go(rig.model.state, to: step.screens)
            next.stack = frames(step.screens)
            rig.model.state = next
            let whites = try await rig.run(0.7).map { $0.white }
            got.append((step.name, whites.max() ?? 1, whites.min() ?? 0))
        }
        print("Dark flow \(look): most and least white " + got.map { String(format: "%@ %.3f %.3f", $0.name, $0.most, $0.least) }.joined(separator: ", "))
        return got
    }


}
