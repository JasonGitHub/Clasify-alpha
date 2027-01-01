import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-448 (Jason "build" 21:00 JST 12-30, Designer 2's ready-colors/spec.md) and
/// CLA-449 (Jason "build" 01:05 JST 12-31): the row of ready colors on the Wheel Color screen, always
/// ten, drawn alone at 4x. What it does: ClasifyCore's `ReadyRowTests`.
@Suite @MainActor struct ReadyColorsTests {
    static let codes = CustomLook.readyWheels.map(\.code), green: UInt32 = 0x33a833

    static func row(_ chosen: Int, custom: UInt32 = green, active: Bool = true) -> ReadyRow {
        ReadyRow(name: chosen == 9 ? "Custom" : CustomLook.readyWheels[chosen].name, codes: codes + [custom], chosen: chosen, active: active)
    }

    /// The picture's sRGB bytes. (`NSBitmapImageRep.colorAt` gives other numbers: 12 to 20 off.)
    struct Shot {
        let bytes: [UInt8], width: Int
        func at(_ x: CGFloat, _ y: CGFloat) -> [Int] {
            let p = (Int(y * 4) * width + Int(x * 4)) * 4
            return [Int(bytes[p]), Int(bytes[p + 1]), Int(bytes[p + 2])]
        }
    }

    func draw(_ row: ReadyRow, measures: PocketMeasures = .phone, look: ScreenGlass = .white) throws -> Shot {
        let palette = PocketPalette.set(look)
        let renderer = ImageRenderer(content: PocketBodyColor(color: BodyColor(code: row.codes[row.chosen]), bar: row.active ? nil : .color, row: row)
            .environment(\.pocketMeasures, measures).environment(\.pocketPalette, palette)
            .frame(width: 300, height: measures.screenHeight - 19).background(palette.glass.fill))
        renderer.scale = 4
        let image = try #require(renderer.cgImage)
        return Shot(bytes: try #require(K3DRimTests.rgba(image, image.width, image.height)), width: image.width)
    }

    static func parts(_ code: UInt32) -> [Int] { [Int(code >> 16 & 255), Int(code >> 8 & 255), Int(code & 255)] }
    static func far(_ a: [Int], _ b: [Int]) -> Int { zip(a, b).map { abs($0 - $1) }.max() ?? 255 }

    /// Ten circles at even steps from 9 to 231, each in its color, on both screens, whatever is chosen
    /// and whether the person has mixed a color or not.
    @Test func theCirclesStandWhereTheSpecSays() throws {
        for (measures, top) in [(PocketMeasures.phone, CGFloat(33)), (.phone43, 9)] {
            for (chosen, custom) in [(0, 0x242424), (0, Self.green), (9, 0x242424), (9, Self.green)] as [(Int, UInt32)] {
                let row = Self.row(chosen, custom: custom), step: CGFloat = 222 / 9
                let shot = try draw(row, measures: measures)
                for (place, code) in row.codes.enumerated() {
                    let x: CGFloat = 39 + step * CGFloat(place), y: CGFloat = top + 27
                    for (dx, dy) in [(0, 0), (-6.5, 0), (6.5, 0), (0, -6.5), (0, 6.5)] as [(CGFloat, CGFloat)] {
                        #expect(Self.far(shot.at(x + dx, y + dy), Self.parts(code)) <= 2, "\(top) \(chosen) \(custom) \(place) \(dx) \(dy)")
                    }
                }
                #expect(Self.far(shot.at(39 + 1.5 * step, top + 27), shot.at(10, top + 27)) < 6, "nothing between two circles")
            }
        }
    }

    /// The ring has a gap of 2 and is on the chosen circle only: dark and 2 wide while the row is
    /// active, grey and thinner while a bar is.
    @Test func theRingIsOnTheChosenColor() throws {
        for look in [ScreenGlass.white, .dark] {
            for chosen in [2, 8, 9] {
                let step: CGFloat = 222 / 9, y: CGFloat = 60
                let on = try draw(Self.row(chosen), look: look), off = try draw(Self.row(chosen, active: false), look: look)
                for place in 0..<10 {
                    let x: CGFloat = 39 + step * CGFloat(place), glass = on.at(10, y)
                    #expect((Self.far(on.at(x, y - 11), glass) > 100) == (place == chosen), "\(look) \(chosen) \(place): the ring")
                    #expect(Self.far(on.at(x, y - 9.4), glass) < 12, "\(look) \(chosen) \(place): the gap")
                    #expect((Self.far(off.at(x, y - 10.7), glass) > 40) == (place == chosen), "\(look) \(chosen) \(place): the grey ring")
                }
                let x: CGFloat = 39 + step * CGFloat(chosen)
                #expect(Self.far(on.at(x, y - 11), off.at(x, y - 10.7)) > 40, "\(look): two colors of ring")
                #expect(Self.far(on.at(x, y - 11.75), on.at(10, y)) > 60 && Self.far(off.at(x, y - 11.75), off.at(10, y)) < 12, "\(look): 2 wide and 1.4 wide")
            }
        }
    }
}

/// In a real window: the turn onto Custom moves the ring at once, and no circle.
@Suite(.serialized, .windowTurn) @MainActor struct ReadyColorsMoveTests {
    @MainActor final class Model: ObservableObject {
        @Published var row: ReadyRow
        init(_ row: ReadyRow) { self.row = row }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        var body: some View {
            PocketBodyColor(color: BodyColor(code: model.row.codes[model.row.chosen]), bar: nil, row: model.row)
                .environment(\.pocketMeasures, .phone).environment(\.pocketPalette, .set(.white))
                .frame(width: 300, height: 281).background(Color.white).motionOn()
        }
    }

    /// The color at a place of the row, on the line of the circles' middles or above it.
    func read(_ window: NSWindow) throws -> (_ x: Double, _ y: Double) -> [Int] {
        let image = try #require(CoverEdgeTests.windowImage(window), "no window picture")
        let bytes = try #require(K3DRimTests.rgba(image, image.width, image.height)), k = Double(image.width) / 300
        return { x, y in
            let p = (Int(y * k) * image.width + Int(x * k)) * 4
            return [Int(bytes[p]), Int(bytes[p + 1]), Int(bytes[p + 2])]
        }
    }

    @Test func onlyTheRingMovesAndItJumps() async throws {
        // The colors that the window gives for a code can differ from the code (its color space), so
        // the picture before the turn is the measure.
        let model = Model(ReadyColorsTests.row(8, custom: 0x242424)), window = TestWindow.open(size: CGSize(width: 300, height: 281), Scene(model: model))
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(0.5)
        let before = try read(window), middles = (0..<10).map { 39 + 222 * Double($0) / 9 }
        withAnimation(.linear(duration: 4)) { model.row = ReadyColorsTests.row(9, custom: 0x242424) }
        try await BrightnessFadeTests.wait(0.4)  // a tenth of an animation, if there were one
        let after = try read(window)
        let dark: ([Int]) -> Bool = { ($0.max() ?? 255) < 90 }
        #expect(dark(before(middles[8], 49)) && !dark(before(middles[9], 49)), "the ring was on Cosmic Orange")
        #expect(!dark(after(middles[8], 49)) && dark(after(middles[9], 49)), "the ring is on Custom at once")
        for (place, x) in middles.enumerated() {
            for dx in [-6.5, 0, 6.5] {
                #expect(ReadyColorsTests.far(before(x + dx, 60), after(x + dx, 60)) <= 2, "circle \(place) at \(dx)")
            }
        }
    }
}

extension PocketSnapshotTests {
    /// The Wheel Color screen on Custom; `bar` nil: the row is active. `mixed` first, then `color`.
    func readyScreen(_ color: UInt32, mixed: BodyColor? = nil, shell: BodyShell = .invisible, bar: BodyColorBar? = nil) -> AppState {
        var s = bodyMenu(.custom, custom: CustomBody(shell: shell, wheel: BodyColor(code: color)), [.bodies, .customBody, .bodyColor(.wheel)])
        s.top.sel = bar.map { $0.rawValue + 1 } ?? 0
        if let mixed { s.custom.wheel = mixed }
        return s
    }

    /// Red on Invisible is Invisible Red, Black is the Black and Silver Black builds' wheel, and on
    /// Invisible it is Invisible: whole devices, at rest and with the center pressed. The other old
    /// colors: `eachOldWheelColorLooksAsToday`.
    @Test(arguments: ["se", "pro-max", "duo-outer"])
    func aReadyColorIsTheBuiltWheel(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name })
        for (build, shell, code) in [(BodyBuild.invisibleRed, BodyShell.invisible, 0xa11d1a), (.invisible, .invisible, 0x242424), (.graphite, .graphite, 0x202123),
                                     (.silver, .silver, 0xffffff), (.silverBlack, .silver, 0x202123)] as [(BodyBuild, BodyShell, UInt32)] {
            var mine = with(.custom, darkModePhone(sel: 1))
            mine.custom = CustomBody(shell: shell, wheel: BodyColor(code: code))
            for (press, zone) in [("rest", ClickWheel.Zone?.none), ("center", .center)] {
                try expectEqual(buildShot(with(build, darkModePhone(sel: 1)), phone, pressed: zone), buildShot(mine, phone, pressed: zone),
                                "ready-\(name)-\(Self.buildName(build))-\(press)")
            }
        }
    }

    /// `build-ten-<phone>-<what>@<scale>x.png`, real size, for the design check: on Custom with nothing
    /// mixed (each shell), with a mixed color (row and bar), and on a ready color.
    @Test func readyColorPicturesForTheDesignCheck() throws {
        let green = BodyColor(hue: 120, strength: 70, brightness: 66)
        for phone in [Self.phones[0], Self.phones[2], Self.duoOuter] {
            var shots: [(String, ColorScheme, AppState)] = []
            for (shell, name) in [(BodyShell.invisible, "invisible"), (.white, "white"), (.graphite, "black"), (.silver, "silver")] {
                for (system, look) in [(ColorScheme.light, "light"), (.dark, "dark")] {
                    var s = readyScreen(0xa75a26, shell: shell)
                    shots.append(("\(name)-\(look)-cosmic-orange", system, s))
                    _ = reduce(&s, .wheel(1), Dependencies(now: { 1 }, random: { _ in 0 }))
                    #expect(s.readyRow.name == "Custom")
                    shots.append(("\(name)-\(look)-custom-not-mixed", system, s))
                }
            }
            shots.append(("invisible-light-custom-mixed", .light, readyScreen(0xffffff, mixed: green)))
            shots.append(("invisible-dark-custom-mixed", .dark, readyScreen(0xffffff, mixed: green)))
            shots.append(("invisible-light-custom-mixed-bar", .light, readyScreen(0xffffff, mixed: green, bar: .strength)))
            for (name, system, state) in shots {
                for scale in [1, 2] {
                    try saveBuild(buildShot(state, phone, system: system, scale: CGFloat(scale)), "ten-\(phone.name)-\(name)@\(scale)x")
                }
            }
        }
    }
}
