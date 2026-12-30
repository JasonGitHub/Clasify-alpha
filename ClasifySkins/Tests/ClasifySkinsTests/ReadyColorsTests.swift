import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-448 (Jason "build" 21:00 JST 12-30, Designer 2's ready-colors/spec.md): the row of ready
/// colors on the Wheel Color screen, drawn alone at 4x. What it does: ClasifyCore's `ReadyRowTests`.
@Suite @MainActor struct ReadyColorsTests {
    static let codes = CustomLook.readyWheels.map(\.code), green: UInt32 = 0x33a833

    static func row(_ chosen: Int, own: Bool = false, active: Bool = true) -> ReadyRow {
        ReadyRow(name: chosen == 9 ? "Custom" : CustomLook.readyWheels[chosen].name, codes: codes + (own ? [green] : []), chosen: chosen, active: active)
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

    /// Nine or ten circles at even steps from 9 to 231, each in its color, on both screens.
    @Test func theCirclesStandWhereTheSpecSays() throws {
        for (measures, top) in [(PocketMeasures.phone, CGFloat(33)), (.phone43, 9)] {
            for own in [false, true] {
                let row = Self.row(0, own: own), step: CGFloat = own ? 222 / 9 : 27.75
                let shot = try draw(row, measures: measures)
                for (place, code) in row.codes.enumerated() {
                    let x: CGFloat = 39 + step * CGFloat(place), y: CGFloat = top + 27
                    for (dx, dy) in [(0, 0), (-6.5, 0), (6.5, 0), (0, -6.5), (0, 6.5)] as [(CGFloat, CGFloat)] {
                        #expect(Self.far(shot.at(x + dx, y + dy), Self.parts(code)) <= 2, "\(top) \(own) \(place) \(dx) \(dy)")
                    }
                }
                if !own { #expect(Self.far(shot.at(52.9, top + 27), shot.at(10, top + 27)) < 6, "nothing between two circles") }
            }
        }
    }

    /// The ring has a gap of 2 and is on the chosen circle only: dark and 2 wide while the row is
    /// active, grey and thinner while a bar is.
    @Test func theRingIsOnTheChosenColor() throws {
        for look in [ScreenGlass.white, .dark] {
            for chosen in [2, 8, 9] {
                let step: CGFloat = 222 / 9, y: CGFloat = 60
                let on = try draw(Self.row(chosen, own: true), look: look), off = try draw(Self.row(chosen, own: true, active: false), look: look)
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

    @Test func theNineMoveOnceAndTheTenthStandsStill() {
        for place in 0..<10 {
            let ten: CGFloat = 9 + 222 * CGFloat(place) / 9, nine: CGFloat = place == 9 ? 231 : 9 + 27.75 * CGFloat(place)
            let before = ReadyColors.middle(place, grown: 0) - nine, after = ReadyColors.middle(place, grown: 1) - ten
            #expect(abs(before) < 1e-9 && abs(after) < 1e-9, "\(place)")
        }
        #expect(PocketBodyColor(color: .start, bar: nil).growTime == 0.26)
    }
}

/// The growth in a real window: the first step on a bar brings the tenth color.
@Suite(.serialized, .windowTurn) @MainActor struct ReadyColorsMoveTests {
    @MainActor final class Model: ObservableObject {
        @Published var row: ReadyRow
        @Published var color = BodyColor(code: 0xa75a26)
        init(_ row: ReadyRow) { self.row = row }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        var body: some View {
            PocketBodyColor(color: model.color, bar: .strength, row: model.row, growTime: 3)
                .environment(\.pocketMeasures, .phone).environment(\.pocketPalette, .set(.white))
                .frame(width: 300, height: 281).background(Color.white).motionOn()
        }
    }

    /// In screen units: the middle of the ninth circle, the area of the tenth, and the darkness of the grey ring.
    struct Read { let ninth: Double, tenth: Double }

    func read(_ window: NSWindow) throws -> Read {
        let image = try #require(CoverEdgeTests.windowImage(window), "no window picture")
        let bytes = try #require(K3DRimTests.rgba(image, image.width, image.height)), k = Double(image.width) / 300
        var orange = 0.0, sum = 0.0, green = 0.0
        for y in Int(50 * k)..<Int(70 * k) {
            for x in Int(200 * k)..<Int(290 * k) {
                let p = (y * image.width + x) * 4, (r, g, b) = (Int(bytes[p]), Int(bytes[p + 1]), Int(bytes[p + 2]))
                if r - b > 90 && r > g + 40 && g > b + 25 { orange += 1; sum += (Double(x) + 0.5) / k }
                if g - r > 60 && g - b > 60 { green += 1 }
            }
        }
        return Read(ninth: sum / max(orange, 1), tenth: green / k / k)
    }

    @Test func theFirstMixedColorGrowsIn() async throws {
        let model = Model(ReadyColorsTests.row(8, active: false)), window = TestWindow.open(size: CGSize(width: 300, height: 281), Scene(model: model))
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(0.5)
        let before = try read(window)
        (model.row, model.color) = (ReadyColorsTests.row(9, own: true, active: false), BodyColor(code: ReadyColorsTests.green))
        var reads: [Read] = []
        let end = CACurrentMediaTime() + 4
        while CACurrentMediaTime() < end {
            try await BrightnessFadeTests.wait(0.1)
            reads.append(try read(window))
        }
        print("ready colors, ninth:tenth " + ([before] + reads).map { String(format: "%.1f:%.0f", $0.ninth, $0.tenth) }.joined(separator: " "))
        let last = try #require(reads.last)
        let start = abs(before.ninth - 261), rest = abs(last.ninth - 236.33), grownTo = abs(last.tenth - 201)
        #expect(start < 0.5 && before.tenth == 0)
        #expect(rest < 0.5 && grownTo < 14)
        #expect(reads.filter { $0.ninth < 260 && $0.ninth > 237 }.count >= 3, "the nine glide")
        #expect(reads.filter { $0.tenth > 5 && $0.tenth < 180 }.count >= 2, "the tenth grows")
        #expect(zip(reads, reads.dropFirst()).allSatisfy { $1.ninth <= $0.ninth + 0.3 && $1.tenth >= $0.tenth - 4 }, "one way only")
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

    /// `build-ready-<phone>-<what>@<scale>x.png`, real size, for the design check.
    @Test func readyColorPicturesForTheDesignCheck() throws {
        let phone = Self.phones[2], duo = Self.duoOuter, green = BodyColor(hue: 120, strength: 70, brightness: 66)
        var shots: [(Phone, String, ColorScheme, AppState)] = []
        for (place, ready) in CustomLook.readyWheels.enumerated() {
            shots.append((phone, "\(place + 1)-\(ready.name.lowercased().replacingOccurrences(of: " ", with: "-"))", .light, readyScreen(ready.code)))
        }
        shots.append((phone, "bar-with-custom", .light, readyScreen(0xffffff, mixed: green, bar: .strength)))
        shots.append((phone, "row-on-custom", .light, readyScreen(0xffffff, mixed: green)))
        for (one, dark) in [(duo, ColorScheme.light), (duo, .dark), (phone, .dark)] {
            shots.append((one, "\(dark == .dark ? "dark-" : "")nine", dark, readyScreen(0x363b4f)))
            shots.append((one, "\(dark == .dark ? "dark-" : "")ten", dark, readyScreen(0xffffff, mixed: green)))
        }
        for (name, code) in [("black", 0x202123), ("white", 0xffffff)] as [(String, UInt32)] {
            shots.append((phone, "silver-shell-dark-\(name)", .dark, readyScreen(code, shell: .silver)))
        }
        for (one, name, system, state) in shots {
            for scale in [1, 2] {
                try saveBuild(buildShot(state, one, system: system, scale: CGFloat(scale)), "ready-\(one.name)-\(name)@\(scale)x")
            }
        }
        // The growth, a frame each 1/6 of the time, in place on the screen (`easeOut` as SwiftUI draws it).
        for step in 0...6 {
            let grown = UnitCurve.easeOut.value(at: Double(step) / 6)
            let row = ReadyRow(name: "Custom", codes: CustomLook.readyWheels.map(\.code) + [green.code], chosen: 9, active: false)
            for scale in [1, 2] {
                let look = buildLook(phone), palette = PocketPalette.set(.white)
                let view = ZStack(alignment: .topLeading) {
                    ReadyColors(row: row, grown: grown).offset(x: 30, y: 33)
                    ForEach(BodyColorBar.allCases, id: \.self) { bar in
                        BodyColorTrack(color: green, bar: bar, active: bar == .strength).offset(x: 30, y: CGFloat(88 + bar.rawValue * 55))
                    }
                }
                .environment(\.pocketPalette, palette)
                .frame(width: 300, height: 262, alignment: .topLeading).background(palette.glass.fill)
                let renderer = ImageRenderer(content: view)
                renderer.scale = CGFloat(scale) * look.screen.width / 300
                try saveBuild(NSBitmapImageRep(cgImage: try #require(renderer.cgImage)), "ready-pro-max-grow-\(step)@\(scale)x")
            }
        }
    }
}
