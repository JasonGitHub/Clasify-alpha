import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408, the Body menu (Designer 2's body-build-spec.md): a person's wheel color of today looks
/// the same as a Custom build, byte by byte, and the pictures of Settings, Body, Custom and the
/// color screens for the design check, 3x: `build-menu-<phone>-<look>-<screen>.png`. The songs are
/// made up and the covers are flat.
extension PocketSnapshotTests {
    /// The phone with the switch on, `build` on the device and `screens` open over Settings.
    func bodyMenu(_ build: BodyBuild, custom: CustomBody = CustomBody(), _ screens: [Screen]) -> AppState {
        var s = with(build, darkModePhone([.settings] + screens))
        s.custom = custom
        return s
    }

    /// The same with `row` selected.
    func bodyMenu(_ build: BodyBuild, custom: CustomBody = CustomBody(), _ screens: [Screen], on row: Row) throws -> AppState {
        var s = bodyMenu(build, custom: custom, screens)
        s.top.sel = try #require(s.rows(for: s.top).firstIndex(of: row), "\(row) is not on \(s.top.screen)")
        return s
    }

    /// A blue wheel with yellow text on Graphite.
    static let blueOnGraphite = CustomBody(shell: .graphite, wheel: BodyColor(hue: 210, strength: 60, brightness: 52),
                                           text: BodyColor(hue: 48, strength: 40, brightness: 92))

    static let oldColors = WheelColor.allCases.filter { $0 != .black }

    /// After the update a person with one of the six colors has it as Custom on Invisible, and
    /// sees today's phone: at rest, and with the center pressed.
    @Test(arguments: ["se", "16", "pro-max", "duo-outer"])
    func eachOldWheelColorLooksAsToday(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name })
        for color in Self.oldColors {
            var today = with(nil, darkModePhone(sel: 1))
            today.wheelColor = color
            var after = with(.custom, darkModePhone(sel: 1))
            after.custom = CustomBody(old: color)
            for (press, zone) in [("rest", ClickWheel.Zone?.none), ("center", .center)] {
                try expectEqual(buildShot(today, phone, pressed: zone), buildShot(after, phone, pressed: zone),
                                "old-\(name)-\(Self.fileName(color))-\(press)")
            }
            // One picture of each on the Pro Max, and the compare sees another color.
            guard name == "pro-max" else { continue }
            try checkAndSave(buildShot(after, phone, scale: 3), phone, .custom, "old-\(Self.fileName(color))")
            let black = with(.invisible, darkModePhone(sel: 1))
            #expect(try differing(buildShot(after, phone), buildShot(black, phone)) > 10_000, "\(color): the wheel is black")
        }
    }

    /// The dark spot under the finger too: none of the six is a light wheel (luminance over 0.6).
    @Test func eachOldWheelColorLooksAsTodayUnderAPress() throws {
        let phone = Self.phones[2], s = darkModePhone(sel: 1)
        for color in Self.oldColors {
            let parts = BuildParts.of(.custom, custom: CustomBody(old: color))
            for zone in [ClickWheel.Zone.menu, .next] {
                func shot(_ parts: BuildParts, _ flat: ClickWheel.Flat) throws -> NSBitmapImageRep {
                    try buildPicture(leaningPhone(s, phone, parts: parts, flat: flat, pressed: zone) { self.leanPress(zone, $0) }, phone)
                }
                try expectEqual(shot(.invisible, .phone(color: color)), shot(parts, .phone(parts: parts)),
                                "old-\(Self.fileName(color))-press-\(zone)")
            }
        }
    }

    /// On a color screen a center press moves to the next bar: the screen shows it, the device stays.
    @Test(arguments: ["se", "pro-max", "duo-outer"])
    func theNextBarChangesTheScreenOnly(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name })
        for part in [BodyColorPart.wheel, .text] {
            let shots = try BodyColorBar.allCases.map { try buildShot(colorScreen(part, bar: $0), phone) }
            for (bar, shot) in zip(BodyColorBar.allCases, shots).dropFirst() {
                try expectEqual(shots[0], shot, .around(buildScreen(phone)), "bar-\(name)-\(part)-\(bar)")
                #expect(try differing(shots[0], shot, .screen(buildScreen(phone))) > 100, "\(part) \(bar): the active bar does not show")
            }
        }
    }

    func colorScreen(_ part: BodyColorPart, bar: BodyColorBar) -> AppState {
        var s = bodyMenu(.custom, custom: Self.blueOnGraphite, [.bodies, .customBody, .bodyColor(part)])
        s.top.sel = bar.rawValue + (part == .wheel ? 1 : 0)  // CLA-448: the ready colors are above the wheel's bars
        return s
    }

    @Test(arguments: ["se", "pro-max", "duo-outer"])
    func bodyMenuPicturesForTheDesignCheck(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name })
        var auto = Self.blueOnGraphite
        auto.text = nil
        let states: [(String, AppState)] = [
            ("settings", try bodyMenu(.graphite, [], on: .bodies)),
            ("body", try bodyMenu(.graphite, [.bodies], on: .build(.graphite))),
            ("body-custom", try bodyMenu(.custom, [.bodies], on: .build(.custom))),
            // As a person first finds it: Invisible, today's Deep Blue, Auto.
            ("custom-start", try bodyMenu(.custom, [.bodies, .customBody], on: .customShell)),
            ("custom-text-auto", try bodyMenu(.custom, custom: auto, [.bodies, .customBody], on: .customWheel)),
            ("custom-text-custom", try bodyMenu(.custom, custom: Self.blueOnGraphite, [.bodies, .customBody], on: .customText)),
            ("wheel-color", colorScreen(.wheel, bar: .color)),
            ("wheel-strength", colorScreen(.wheel, bar: .strength)),
            ("wheel-brightness", colorScreen(.wheel, bar: .brightness)),
            ("text-color", colorScreen(.text, bar: .color)),
        ]
        for (screen, s) in states {
            for (look, system) in [("white", ColorScheme.light), ("dark", .dark)] {
                let shot = try buildShot(s, phone, system: system, scale: 3)
                #expect(shot.pixelsWide == Int(phone.size.width) * 3 && shot.pixelsHigh == Int(phone.size.height) * 3)
                try saveBuild(shot, "menu-\(name)-\(look)-\(screen)")
            }
        }
    }
}
