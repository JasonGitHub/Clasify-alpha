import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-445, check only: the pictures for Designer 2's MATCH, real size at 1x and 2x (3x where
/// the reference pictures are 3x): `build-mac-<phone>-<build>-<what>@<scale>x.png`.
extension PocketSnapshotTests {
    func savePictures(_ phone: Phone, _ name: String, scales: [Int] = [1, 2], _ shot: (CGFloat) throws -> NSBitmapImageRep) throws {
        for scale in scales {
            let picture = try shot(CGFloat(scale))
            #expect(picture.pixelsWide == Int(phone.size.width) * scale && picture.pixelsHigh == Int(phone.size.height) * scale)
            try saveBuild(picture, "mac-\(phone.name)-\(name)@\(scale)x")
        }
    }

    /// At rest, a turn at the lower right, a press on Next, and the center pressed.
    func saveStates(_ state: AppState, _ phone: Phone, _ name: String) throws {
        let parts = BuildParts.of(state.shownBuild, custom: state.custom)
        try savePictures(phone, "\(name)-rest", scales: [1, 2, 3]) { try buildShot(state, phone, scale: $0) }
        try savePictures(phone, "\(name)-center") { try buildShot(state, phone, pressed: .center, scale: $0) }
        try savePictures(phone, "\(name)-turn") { scale in
            try buildPicture(leaningPhone(state, phone, parts: parts, flat: .phone(parts: parts), pressed: nil) {
                .turn(at: CGPoint(x: $0 * 0.78, y: $0 * 0.78), size: $0)
            }, phone, scale: scale)
        }
        try savePictures(phone, "\(name)-next") { scale in
            try buildPicture(leaningPhone(state, phone, parts: parts, flat: .phone(parts: parts), pressed: .next) { self.leanPress(.next, $0) }, phone, scale: scale)
        }
    }

    @Test(arguments: [BodyBuild.graphite, .silver, .silverBlack])
    func macBodies(build: BodyBuild) throws {
        try saveStates(with(build, darkModePhone(sel: 1)), Self.phones[2], Self.buildName(build))
    }

    @Test func macBodiesCustom() throws {
        for (shell, wheel, code) in [(BodyShell.silver, "white", 0xffffff), (.silver, "yellow", 0xf2c94c), (.silver, "blue", 0x2b62c9),
                                     (.graphite, "red", 0xa11d1a), (.graphite, "white", 0xffffff)] as [(BodyShell, String, UInt32)] {
            var s = with(.custom, darkModePhone(sel: 1))
            s.custom = CustomBody(shell: shell, wheel: BodyColor(code: code))
            try saveStates(s, Self.phones[2], "custom-\(shell.title.lowercased())-\(wheel)")
        }
    }

    @Test func macBodiesNames() throws {
        let phone = Self.phones[2]
        let screens: [(String, AppState)] = [
            ("settings", try bodyMenu(.graphite, [], on: .bodies)), ("list", try bodyMenu(.graphite, [.bodies], on: .build(.graphite))),
            ("custom", try bodyMenu(.custom, custom: CustomBody(shell: .graphite), [.bodies, .customBody], on: .customShell)),
            ("about", with(.graphite, darkModePhone([.settings, .about]))),
        ]
        for (name, s) in screens { try savePictures(phone, "name-\(name)") { try buildShot(s, phone, scale: $0) } }
    }

    @Test func macBodiesOnTheSmallScreens() throws {
        for phone in Self.buildPhones where ["se", "duo-outer"].contains(phone.name) {
            for build in [BodyBuild.graphite, .silver] {
                try saveStates(with(build, darkModePhone(sel: 1)), phone, Self.buildName(build))
            }
        }
        let max = Self.phones[2]
        try savePictures(max, "silver-dark") { try buildShot(with(.silver, darkModePhone(sel: 1)), max, system: .dark, scale: $0) }
    }
}
