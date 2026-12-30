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

    /// The dark spot under the finger too: none of the six is a light wheel (luminance over 0.6).

    /// On a color screen a center press moves to the next bar: the screen shows it, the device stays.

    func colorScreen(_ part: BodyColorPart, bar: BodyColorBar) -> AppState {
        var s = bodyMenu(.custom, custom: Self.blueOnGraphite, [.bodies, .customBody, .bodyColor(part)])
        s.top.sel = bar.rawValue
        return s
    }

}
