import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408, the rule "only the five parts change" (plan section 5), part 1: with the switch on,
/// Invisible is today's device, pixel for pixel, on every phone, screen and press. The switch does
/// nothing on the Mac. `BuildScreenEqualTests` has the other builds.
extension PocketSnapshotTests {
    /// The phones that draw a build: SE, 16, Pro Max and the Duo's front.
    static let buildPhones = phones + [duoOuter]
    static let buildScale: CGFloat = 2

    /// `state` with the switch on and `build` chosen; nil: the switch off, today's device.
    func with(_ build: BodyBuild?, _ state: AppState) -> AppState {
        var s = state
        s.bodyBuildOff = build == nil
        s.bodyBuild = build ?? .invisible
        return s
    }

    /// `state` in the shape of `phone`'s window.
    func shaped(_ state: AppState, _ phone: Phone) -> AppState {
        phone.name == Self.duoOuter.name ? onDuoOuter(state) : state
    }

    /// The screen's rectangle on `phone`, in points.
    func buildScreen(_ phone: Phone) -> CGRect { buildLook(phone).screen }

    func buildLook(_ phone: Phone) -> PhoneLook {
        phone.name == Self.duoOuter.name ? PhoneLook.outer43(size: phone.size, safe: phone.safe)
            : PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
    }

    /// The device at a fixed time, with flat covers. It saves nothing.
    func buildShot(_ state: AppState, _ phone: Phone, system: ColorScheme = .light, pressed: ClickWheel.Zone? = nil,
                   time: Double = 1, scale: CGFloat = Self.buildScale) throws -> NSBitmapImageRep {
        try buildPicture(
            PocketSkin(state: shaped(state, phone), interactive: false, pressed: pressed, phone: true)
                .environment(\.colorScheme, system),
            phone, time: time, scale: scale)
    }

    func buildPicture(_ view: some View, _ phone: Phone, time: Double = 1, scale: CGFloat = Self.buildScale) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, Artwork { Self.flatCover($0) })
            .environment(\.animationTime, time)
            .environment(\.aboutBarReady, true)
            .frame(width: phone.size.width, height: phone.size.height))
        renderer.scale = scale
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage, "\(phone.name): no picture"))
    }

    /// The phone with its wheel leaning, as under a finger: `PocketSkin` draws a lean from touches
    /// only, so this puts the same parts together, with the main menu. With `hold`, the hold switch too.
    func leaningPhone(_ state: AppState, _ phone: Phone, parts: BuildParts, flat: ClickWheel.Flat, pressed: ClickWheel.Zone?,
                      hold: Bool = false, lean: @escaping (_ side: CGFloat) -> ClickWheel.Lean) -> some View {
        let s = shaped(state, phone), short = phone.name == Self.duoOuter.name
        let measures = short ? PocketMeasures.phone43 : .phone
        let setting = HoldSwitch.Setting(on: s.hold, touch: {}, tap: {}, slide: {}, send: { _ in })
        return PhoneBody(screenHeight: measures.screenHeight, short: short, parts: parts, hold: hold ? setting : nil) {
            PocketScreen(state: s, bezel: false)
        } wheel: { side, button in
            // The play mark's place is `PocketSkin.phoneBody`'s.
            let play = CGPoint(x: side / 2, y: (ClickWheel.size - 17 - 9.6 * ClickWheel.Flat.glyphScale / 2) * side / ClickWheel.size)
            ClickWheel(
                input: { _ in }, color: .black, catchesScroll: false, pressed: pressed, wheelSize: side, buttonRadius: button,
                labelSpots: ClickWheel.labelSpots(size: side).merging([.play: play]) { $1 },
                flat: flat, pressAreas: .quarters, lean: lean(side))
        }
        .modifier(PhonePalette(state: s))
        .environment(\.pocketMeasures, measures)
    }

    /// The wheel tipped under a press on `zone`'s label.
    func leanPress(_ zone: ClickWheel.Zone, _ side: CGFloat) -> ClickWheel.Lean {
        .press(at: ClickWheel.labelSpots(size: side)[zone] ?? .zero, size: side)
    }

    /// How many pixels of `area` differ between two pictures of one size.
    func differing(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, _ area: BuildArea = .whole, scale: CGFloat = Self.buildScale) throws -> Int {
        try #require(a.pixelsWide == b.pixelsWide && a.pixelsHigh == b.pixelsHigh && a.bytesPerRow == b.bytesPerRow
            && a.bitsPerPixel == b.bitsPerPixel && !a.isPlanar && !b.isPlanar)
        let (p, q) = (try #require(a.bitmapData), try #require(b.bitmapData))
        let found = area.differing(p, q, width: a.pixelsWide, height: a.pixelsHigh, rowBytes: a.bytesPerRow,
                                   pixel: a.bitsPerPixel / 8, scale: scale)
        try #require(found.of > 10_000, "the area is empty: \(area)")
        return found.pixels
    }

    /// Expects no pixel of `area` to differ. If one does, both pictures are saved
    /// (`build-differs-<name>-<a or b>.png`).
    func expectEqual(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, _ name: String) throws {
        try expectEqual(a, b, .whole, name)
    }

    /// The same, for one area of the pictures.
    func expectEqual(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, _ area: BuildArea, _ name: String) throws {
        let pixels = try differing(a, b, area)
        #expect(pixels == 0, "\(name): \(pixels) pixels differ")
        guard pixels > 0 else { return }
        try saveBuild(a, "differs-\(name)-a")
        try saveBuild(b, "differs-\(name)-b")
    }

    func saveBuild(_ shot: NSBitmapImageRep, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let png = try #require(shot.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("build-\(name).png"))
    }

    /// A first launch's Hello: during the opening, as its screen comes on, and at the center's hint.
    static let helloTimes: [(name: String, time: Double)] = [
        ("opening", 100.9), ("screen-on", 101.8), ("hint", 100 + FirstHello.opening + FirstHello.glowAt + 0.6),
    ]

    @Test(arguments: ["se", "16", "pro-max", "duo-outer"])
    func invisibleIsTodaysDevice(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name })
        for (screen, screens, sel) in [("main", [Screen](), 1), ("now", [.now], 0), ("cover-flow", [.coverFlow], 2)] {
            let s = darkModePhone(screens, sel: sel)
            try expectEqual(buildShot(with(nil, s), phone), buildShot(with(.invisible, s), phone), "invisible-\(name)-\(screen)")
        }
        try AppState.$firstRunFadeOn.withValue(true) {
            let s = FirstHelloSnapshotTests().hello()
            for (at, time) in Self.helloTimes {
                try expectEqual(buildShot(with(nil, s), phone, time: time), buildShot(with(.invisible, s), phone, time: time),
                                "invisible-\(name)-hello-\(at)")
            }
        }
        // The compare sees another wheel on the same screen.
        let s = darkModePhone(sel: 1)
        #expect(try differing(buildShot(with(nil, s), phone), buildShot(with(.invisibleRed, s), phone)) > 10_000)
    }

    /// The three presses: a key on the ring (MENU), a turn, and the center.
    @Test(arguments: ["se", "16", "pro-max", "duo-outer"])
    func invisibleIsTodaysDeviceUnderEachPress(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name })
        let s = darkModePhone(sel: 1)
        func shot(_ flat: ClickWheel.Flat, _ zone: ClickWheel.Zone?, _ lean: @escaping (CGFloat) -> ClickWheel.Lean) throws -> NSBitmapImageRep {
            try buildPicture(leaningPhone(s, phone, parts: .invisible, flat: flat, pressed: zone, lean: lean), phone)
        }
        let rest = try shot(.phone(color: .black), nil) { _ in ClickWheel.Lean() }
        let presses: [(String, ClickWheel.Zone?, (CGFloat) -> ClickWheel.Lean)] = [
            ("menu", .menu, { self.leanPress(.menu, $0) }),
            ("turn", nil, { ClickWheel.Lean.turn(at: CGPoint(x: $0 * 0.85, y: $0 * 0.4), size: $0) }),
            ("center", .center, { _ in ClickWheel.Lean() }),
        ]
        for (press, zone, lean) in presses {
            let today = try shot(.phone(color: .black), zone, lean)
            try expectEqual(today, shot(.phone(parts: .invisible), zone, lean), "invisible-\(name)-press-\(press)")
            #expect(try differing(today, rest) > 0, "\(press): the press does not show")
        }
        // The whole skin's center press too.
        try expectEqual(buildShot(with(nil, s), phone, pressed: .center), buildShot(with(.invisible, s), phone, pressed: .center),
                        "invisible-\(name)-skin-center")
    }

    /// The Mac app and the Mac App Store app draw no build, with the test switch on too.
    @Test func theMacDrawsNoBuild() throws {
        for platform in [Platform.mac, .macStore] {
            for color in [DeviceColor.silver, .black] {
                var s = sampleState(platform: platform)
                s.deviceColor = color
                func shot(_ build: BodyBuild?) throws -> NSBitmapImageRep {
                    let renderer = ImageRenderer(content: PocketSkin(state: with(build, s), interactive: false).environment(\.animationTime, 1))
                    renderer.scale = Self.buildScale
                    return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
                }
                let today = try shot(nil)
                for build in BodyBuild.allCases {
                    try expectEqual(today, shot(build), "\(platform)-\(color.rawValue)-\(Self.buildName(build))")
                }
            }
        }
    }

    static func buildName(_ build: BodyBuild) -> String { build.title.lowercased().replacingOccurrences(of: " ", with: "-") }
}
