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

    @Test func theDarkCoverFlowPanelAndAbout() throws {
        let m = PocketMeasures.phone
        func near(_ a: [Int], _ b: [Int]) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) <= 4 } }
        for phone in Self.phones where phone.name != "16" {
            for look in [ScreenGlass.white, .dark] {
                let dark = look == .dark
                let (panel, _) = panelState(PanelCase(name: "dark-flow", dark: false, songs: 14, scrolled: false), phone: true)
                var flow = panel
                flow.stack.removeLast()
                let strip = try darkFlowShot(flow, phone, "cover-flow", look)
                let ground = darkFlowColor(strip, phone, 4, m.screenHeight - 4)
                #expect(dark ? (0..<40).contains(ground.max()!) : ground.min()! > 230, "\(phone.name) \(look): Cover Flow's glass \(ground)")
                var open = panel
                open.scrollUntil = 1e12  // the scroll bar shows
                let back = try darkFlowShot(open, phone, "song-panel", look)
                // The panel's face: the gap between a row's title and its time.
                let face = darkFlowColor(back, phone, AlbumPanel.left + 150, 19 + AlbumPanel.top + m.panelBar + m.panelRow * 4.5)
                #expect(near(face, dark ? [0x1d, 0x21, 0x25] : [0xf4, 0xf6, 0xf8]), "\(phone.name) \(look): the panel \(face)")
                for (off, name) in [(0, "about-top"), (2, "about-bottom")] {
                    let about = try darkFlowShot(aboutState(off: off, glass: look), phone, name, look)
                    let glass = darkFlowColor(about, phone, 4, m.screenHeight - 4)
                    #expect(dark ? (0..<40).contains(glass.max()!) : glass.min()! > 230, "\(phone.name) \(look): About's glass \(glass)")
                }
                _ = try darkFlowShot(aboutState(known: false, glass: look), phone, "about-loading", look)
                try AppState.$founderEditionOn.withValue(true) {
                    _ = try darkFlowShot(aboutState(glass: look), phone, "about-founder", look)
                }
            }
        }
    }

    /// #1460: the time when each pose stands whole and still, with About opened at 0, and a point
    /// (pixels of the 440 px picture) in the middle of a gap in the headband.
    static let cappyPoses: [(pose: AboutPose, time: Double, gap: (x: Int, y: Int))] = [
        (.wave, 0.5, (245, 32)), (.stand, 2, (244, 31)), (.think, 6, (244, 31)), (.boba, 12, (243, 31)), (.sleep, 24.5, (153, 193)),
    ]

    /// #1460: Dark draws the dark picture of each pose, and White the picture it always had. The
    /// ground is black, so the old picture's white gap shows, and the dark one's clear gap does not.
    /// Pictures for the MATCH: `dark-flow-<phone>-cappy-<pose>-<look>@3x.png`.
    @Test func darkDrawsTheDarkCappyInEveryPose() throws {
        #expect(Set(Self.cappyPoses.map(\.pose)) == Set(AboutPose.allCases))
        #expect(PocketAbout.poses.count == AboutPose.allCases.count && PocketAbout.darkPoses.count == AboutPose.allCases.count)
        for (pose, time, gap) in Self.cappyPoses {
            #expect(PocketAbout.pictureName(pose, dark: false) == "about-hp-\(pose)")
            #expect(PocketAbout.pictureName(pose, dark: true) == "about-hp-dark-\(pose)")
            let state = aboutState(off: 2)
            #expect(state.aboutPose(at: time).pose == pose)
            /// The gap's grey, 0 to 255. Cappy is 110 pt here, so 4x is one pixel per picture pixel.
            func level(_ palette: PocketPalette) throws -> Double {
                let scene = PhoneAboutEnd(state: state, cappy: 110)
                    .environment(\.pocketPalette, palette).environment(\.pocketMeasures, .phone).environment(\.animationTime, time)
                    .background(Color.black)
                let renderer = ImageRenderer(content: scene)
                renderer.scale = 4
                let grey = CoverEdgeTests.Grey(try #require(renderer.cgImage))
                return grey[(grey.width - 440) / 2 + gap.x, gap.y]
            }
            let dark = try level(.dark), white = try level(.white)
            #expect(dark < 10 && white > 240, "\(pose): the headband's gap is \(dark) in Dark, \(white) in White")
            for phone in Self.phones where phone.name != "16" {
                for look in [ScreenGlass.white, .dark] {
                    _ = try darkFlowShot(aboutState(off: 2, glass: look), phone, "cappy-\(pose)", look, time: time)
                }
            }
        }
    }

    /// White and the Mac draw the values that the views had before the palette.
    @Test func whiteAndTheMacKeepTheBuiltColors() {
        for p in [PocketPalette.mac, .white] {
            #expect(p.flowName == Color(hex: 0x000000) && p.flowArtist == Color(hex: 0x1b1f24))
            #expect(p.flowEdge == Color(hex: 0x000000, opacity: 0.12) && p.coverEdge == nil && p.panelEdge == nil)
            #expect(p.panel == Color(hex: 0xf4f6f8) && p.panelLine == Color(hex: 0x000000, opacity: 0.06))
            #expect(p.panelBar == .init(hex: [(0, 0xb0bccd), (0.44, 0x8a9db6), (0.56, 0x7d92ae), (1, 0x6d84a2)]))
            #expect(p.panelShadow == Color(hex: 0x000000, opacity: AlbumPanel.shadowOpacity) && p.panelShadowRadius == AlbumPanel.shadowRadius)
            #expect(p.aboutName == .init(hex: [(0, 0x7d8892), (0.3, 0x5a646e), (0.52, 0x262c33), (0.7, 0x3c444d), (1, 0x8f99a3)]))
            #expect(p.aboutLines == .init(hex: [(0, 0x9aa4ae), (0.3, 0x76808a), (0.52, 0x46505a), (0.7, 0x5a646e), (1, 0xa7b1bb)]))
            #expect(p.plateBelow == Color(hex: 0xffffff, opacity: 0.9) && p.plateAbove == Color(hex: 0x000000, opacity: 0.18))
            #expect(p.textBelow == Color(hex: 0xffffff, opacity: 0.85) && p.textAbove == Color(hex: 0x000000, opacity: 0.12))
            #expect(p.cappyShadow == Color(hex: 0x1b1f24, opacity: 0.2) && !p.darkCappy && p.value == Color(hex: 0x1f6fd1))
            #expect(p.ink == Color(hex: 0x1b1f24) && p.scrollBar == Color(hex: 0x5d6772))
            #expect(p.shapeFirst == ShapeRow.firstColor && p.shapeSecond == ShapeRow.secondColor)
        }
        // The blue selection's line does not change in Dark; the other rows' does.
        #expect(AlbumPanel.line(selected: true, .dark) == Color(hex: 0x000000, opacity: 0.06))
        #expect(AlbumPanel.line(selected: false, .dark) == Color(hex: 0xffffff, opacity: 0.07))
    }

    /// Dark: a cover that flies or turns keeps its light edge the whole way, from the strip's
    /// 0.5 pt to Now Playing's 0.6 pt. White draws no light edge, as built.
    @Test func aFlyingOrTurningCoverKeepsItsEdgeInTheDark() throws {
        let m = PocketMeasures.phone
        #expect(CoverLeap.edgeWidth(0, m: m) == 0.5)
        #expect(abs(CoverLeap.edgeWidth(1, m: m) * m.nowCoverSide / m.flowSide - PocketPalette.coverEdgeWidth) < 1e-9)
        let image = try #require(Self.solidImage(red: 0.08, green: 0.08, blue: 0.08))
        let (state, _) = panelState(PanelCase(name: "edge", dark: true, songs: 9, scrolled: false), phone: true)
        let panel = try #require(AlbumPanel.Shown(state))
        /// Pixels lighter than the cover (20): only the light edge, as the ground is black.
        func light(_ view: some View, _ palette: PocketPalette) throws -> Int {
            let scene = ZStack(alignment: .topLeading) { Color.black; view }
                .environment(\.pocketMeasures, m).environment(\.pocketPalette, palette)
                .environment(\.artwork, Artwork { _ in image })
                .frame(width: 300, height: 285)
            let renderer = ImageRenderer(content: scene)
            renderer.scale = 3
            return CoverEdgeTests.Grey(try #require(renderer.cgImage)).values.filter { $0 > 32 }.count
        }
        for part in [0.0, 0.5, 1.0] {
            let view = CoverLeap(leap: part, image: image).offset(x: 60, y: 20)
            let dark = try light(view, .dark), white = try light(view, .white)
            #expect(dark > 300 && white == 0, "flight \(part): \(dark) light pixels in Dark, \(white) in White")
        }
        let turn = AlbumPanelCard(turn: 0.1, panel: panel, state: state), fly = CoverFly(fly: 1, panel: panel, state: state)
        let turned = (dark: try light(turn, .dark), white: try light(turn, .white))
        #expect(turned.dark > 300 && turned.white == 0, "the panel's turn: \(turned)")
        let flown = (dark: try light(fly, .dark), white: try light(fly, .white))
        #expect(flown.dark > 300 && flown.white == 0, "the panel's flight at its landing: \(flown)")
    }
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

    @Test func noMoveShowsALightFrameInTheDark() async throws {
        // The control: with White the same reads see the glass in every frame. First run on the Mac:
        // White never under 0.084 (the doors), Dark never over 0.024 (Now Playing's own light parts).
        for step in try await Self.walk(.white) {
            #expect(step.least > 0.05, "White, \(step.name): a read with only \(step.least) white, so the measure does not see the glass")
        }
        for step in try await Self.walk(.dark) {
            #expect(step.most < 0.05, "Dark, \(step.name): a read with \(step.most) white")
        }
    }

    @Test func autosChangeShowsInOneFrame() async throws {
        for screens in [[Screen.main, .coverFlow], [.main, .coverFlow, .albumPanel(album: Self.album)], [.main, .settings, .about]] {
            let rig = Rig(Self.at(screens, .white))
            defer { rig.close() }
            let before = try await rig.run(0.6).map { $0.mean }
            let light = try #require(before.last)
            rig.model.state.phoneLook = .dark
            let means = try await rig.run(0.5).map { $0.mean }
            let dark = try #require(means.last)
            #expect(light - dark > 40, "\(screens.last!): White \(light), Dark \(dark)")
            // Each read is the old look or the new one, never a mix, and it does not go back.
            let changed = means.map { abs($0 - dark) < abs($0 - light) }
            for (mean, new) in zip(means, changed) {
                #expect(abs(mean - (new ? dark : light)) < 0.04 * (light - dark), "\(screens.last!): a mixed frame, \(mean) between \(light) and \(dark)")
            }
            #expect(changed == changed.sorted { !$0 && $1 }, "\(screens.last!): the look went back")
        }
    }
}
