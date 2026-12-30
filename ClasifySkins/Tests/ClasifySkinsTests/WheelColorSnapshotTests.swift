import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Jason "Go with A and build" 03:31 JST 12-18 (Designer 2's wheel-color-build-spec.md): the
/// iPhone's Wheel setting changes the ring's two colors and its labels only. Pictures for
/// Designer 2's MATCH: `phone-<phone>-wheel-<color>-<glass>.png` (Settings › Wheel with Color
/// selected, CLA-373; `-1x` for 1x; `-dark` for the dark look) and `wheel-color-<color>-<rest|press-menu|press-center>.png`
/// (the Pro Max's 308 point wheel alone, 2x, and `-1x`). CLA-408: with the bodies off, the look that
/// a saved color must keep after its move to Custom (`BodyMenuTests`).
extension PocketSnapshotTests {
    /// The spec's table: ring top, ring bottom, labels.
    static let wheelTable: [WheelColor: (UInt32, UInt32, UInt32)] = [
        .black: (0x242424, 0x181818, 0x999999),
        .silver: (0xbabec1, 0xaeb2b4, 0x3a4047),  // wheel-calm (Jason 12:28 JST 12-18): was fbfcfc, eceeef, 8d939a
        .red: (0x7c1211, 0x6d0609, 0xcdb8b6),  // wheel-calm: was cc0014, b20012, ececec
        .burgundy: (0x521a23, 0x48161f, 0xb99aa0),
        .midnight: (0x252d34, 0x21272e, 0x9aa3ad),
        .deepBlue: (0x363b4f, 0x2e3345, 0xa3a9bb),
        .cosmicOrange: (0xa75a26, 0x98501f, 0xf6ece4),  // wheel-calm: was ff8730, e6752a, 3a1503
    ]

    static func fileName(_ color: WheelColor) -> String { color.rawValue.lowercased().replacingOccurrences(of: " ", with: "-") }

    /// The row's words, and each color's ring and labels as the spec's table; the center and
    /// Black stay today's `Flat.phone`.
    @Test func eachWheelColorIsTheSpecsRingAndLabels() {
        var s = phoneLibrary()
        s.bodyBuildOff = true
        for color in WheelColor.allCases {
            s.wheelColor = color
            #expect(Labels.row(.wheelColor, on: .settings, in: s) == Labels.RowText(label: "Color", value: color.rawValue))  // CLA-373: Wheel › Color
            let (top, bottom, label) = Self.wheelTable[color]!
            let flat = ClickWheel.Flat.phone(color: color)
            #expect(flat.ring == [Color(hex: top), Color(hex: bottom)], "\(color)")
            #expect(flat.label == Color(hex: label), "\(color)")
            #expect(flat.center == ClickWheel.Flat.phone.center, "\(color): the center stays")
        }
        #expect(ClickWheel.Flat.phone(color: .black) == ClickWheel.Flat.phone, "Black is today's wheel")
    }

    /// The whole phone: the ring takes the color, the center and the body stay. Black is
    /// pixel for pixel today's phone.
    @Test func theWheelTakesTheColorAndTheRestStays() throws {
        let phone = Self.phones[2]
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        var s = phoneLibrary()
        s.bodyBuildOff = true
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        let today = try renderDark(s, phone, "wheel-check-today", artwork: .none).bitmap
        // A ring point between MENU and next, away from the labels and the edge lines.
        let ring = (x: Int((look.wheel.midX + look.wheel.width * 0.25) * 2), y: Int((look.wheel.midY - look.wheel.width * 0.25) * 2))
        let center = (x: Int(look.wheel.midX * 2), y: Int(look.wheel.midY * 2))
        let body = (x: 4, y: Int(look.screen.midY * 2))
        for color in WheelColor.allCases {
            s.wheelColor = color
            let shot = try renderDark(s, phone, "wheel-check-\(Self.fileName(color))", artwork: .none).bitmap
            if color == .black {
                #expect(shot.representation(using: .png, properties: [:]) == today.representation(using: .png, properties: [:]))
                continue
            }
            let (top, bottom, _) = Self.wheelTable[color]!
            let got = srgb(shot, ring.x, ring.y)
            // The table's colors read back through the same renderer (on the Mac it does not
            // draw in sRGB, so a color reads back a few levels off its hex: run 50127835776).
            let (want0, want1) = (try swatch(top), try swatch(bottom))
            // Between the ring's top and bottom colors (the gradient), within 3 levels.
            for i in 0..<3 {
                let (a, b) = (want0[i], want1[i])
                #expect(got[i] >= min(a, b) - 3 && got[i] <= max(a, b) + 3, "\(color): ring \(got)")
            }
            #expect(srgb(shot, center.x, center.y) == srgb(today, center.x, center.y), "\(color): the center stays")
            #expect(srgb(shot, body.x, body.y) == srgb(today, body.x, body.y), "\(color): the body stays")
        }
    }

    /// One color drawn alone by `ImageRenderer` at 2x and read back as sRGB, as `srgb` reads a shot.
    func swatch(_ hex: UInt32) throws -> [Int] {
        let renderer = ImageRenderer(content: Color(hex: hex).frame(width: 8, height: 8))
        renderer.scale = CGFloat(Snapshot.scale)
        return srgb(NSBitmapImageRep(cgImage: try #require(renderer.cgImage)), 8, 8)
    }

    /// The wheel alone (308 points, the Pro Max's) in one color, at rest or pressed.
    func renderColorWheel(_ color: WheelColor, _ name: String, pressed: ClickWheel.Zone? = nil,
                          lean: ClickWheel.Lean = .init(), scale: Int) throws {
        let side = Self.tiltWheel
        let wheel = ClickWheel(
            input: { _ in }, color: .black, catchesScroll: false, pressed: pressed, wheelSize: side,
            buttonRadius: side * PhoneLook.buttonShare / 2, labelSpots: ClickWheel.labelSpots(size: side),
            flat: .phone(color: color), lean: lean)
        let renderer = ImageRenderer(content: wheel.padding(Self.tiltPad).background(Color.black))
        renderer.scale = CGFloat(scale)
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            let file = "wheel-color-\(Self.fileName(color))-\(name)\(scale == 1 ? "-1x" : "").png"
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(file))
        }
    }

    /// Designer 2's MATCH: Settings › Wheel with Color selected for each value (Pro Max and SE,
    /// White and Dark, 2x and 1x, and Stay On's dimmed screen), and each wheel at rest, with a ring press
    /// (its spot) and with a center press.
    @Test func wheelColorPicturesForTheDesignCheck() throws {
        for color in WheelColor.allCases {
            let name = Self.fileName(color)
            for phone in Self.phones where phone.name != "16" {
                for glass in [ScreenGlass.white, .dark] {
                    var s = phoneLibrary()
                    s.bodyBuildOff = true
                    s.phoneLook = glass
                    s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .settingsGroup(.wheel))]
                    s.top.sel = try #require(s.rows(for: s.top).firstIndex(of: .wheelColor))
                    s.wheelColor = color
                    for scale in [2, 1] {
                        _ = try renderDark(s, phone, "wheel-\(name)-\(glass.rawValue.lowercased())", artwork: .none, scale: scale)
                    }
                }
                var dark = phoneLibrary()
                dark.bodyBuildOff = true
                dark.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .settingsGroup(.wheel))]
                dark.top.sel = try #require(dark.rows(for: dark.top).firstIndex(of: .wheelColor))
                dark.wheelColor = color
                dark.keepScreenOn = true
                dark.backlightDark = true
                _ = try renderDark(dark, phone, "wheel-\(name)-stay-on", artwork: .none)
            }
            for scale in [2, 1] {
                try renderColorWheel(color, "rest", scale: scale)
                try renderColorWheel(color, "press-menu", pressed: .menu, lean: try pressLean(.menu), scale: scale)
                try renderColorWheel(color, "press-center", pressed: .center, scale: scale)
            }
        }
    }

    /// Designer 3's MATCH for the calmer Silver, Red and Cosmic Orange (wheel-calm-build-spec.md,
    /// Jason 12:28 JST 12-18): the whole phone, Pro Max and SE, White and Dark screen, the wheel at
    /// rest, with a ring press (MENU) and with a center press, 2x and 1x:
    /// `phone-<phone>-wheel-calm-<color>-<glass>-<rest|press-ring|press-center>.png` and `-1x`.
    @Test func calmerWheelPicturesForTheDesignCheck() throws {
        for color in [WheelColor.silver, .red, .cosmicOrange] {
            for phone in Self.phones where phone.name != "16" {
                for glass in [ScreenGlass.white, .dark] {
                    var s = phoneLibrary()
                    s.bodyBuildOff = true
                    s.phoneLook = glass
                    s.wheelColor = color
                    s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .settingsGroup(.wheel))]
                    s.top.sel = try #require(s.rows(for: s.top).firstIndex(of: .wheelColor))
                    for (press, zone) in [("rest", ClickWheel.Zone?.none), ("press-ring", .menu), ("press-center", .center)] {
                        let name = "wheel-calm-\(Self.fileName(color))-\(glass.rawValue.lowercased())-\(press)"
                        for scale in [2, 1] {
                            let skin = PocketSkin(state: s, interactive: false, pressed: zone, phone: true)
                                .environment(\.phoneSafeArea, phone.safe)
                                .environment(\.animationTime, 1)
                                .frame(width: phone.size.width, height: phone.size.height)
                            let renderer = ImageRenderer(content: skin)
                            renderer.scale = CGFloat(scale)
                            let image = try #require(renderer.cgImage)
                            #expect(image.width == Int(phone.size.width) * scale)
                            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
                               let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                                let file = "phone-\(phone.name)-\(name)\(scale == 1 ? "-1x" : "").png"
                                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(file))
                            }
                        }
                    }
                }
            }
        }
    }
}
