import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-467 (white-body/spec.md): White is Invisible's twin in white. The colors of its parts, and that
/// each part stands where Invisible's does. Pictures for Designer 3, 3x: `build-<phone>-white-<what>.png`.
extension PocketSnapshotTests {
    private struct Pixels {
        let bytes: [UInt8], width: Int, scale: CGFloat

        func at(_ x: CGFloat, _ y: CGFloat) -> [Int] {
            let start = (Int(y * scale) * width + Int(x * scale)) * 4
            return (0..<3).map { Int(bytes[start + $0]) }
        }
    }

    private func pixels(_ shot: NSBitmapImageRep, _ scale: CGFloat) throws -> Pixels {
        let image = try #require(shot.cgImage)
        let bytes = try #require(K3DRimTests.rgba(image, shot.pixelsWide, shot.pixelsHigh))
        return Pixels(bytes: bytes, width: shot.pixelsWide, scale: scale)
    }

    private func near(_ got: [Int], _ hex: UInt32, _ limit: Int = 1) -> Bool {
        let want = [16, 8, 0].map { Int((hex >> UInt32($0)) & 0xff) }
        return zip(got, want).allSatisfy { abs($0 - $1) <= limit }
    }

    @Test(arguments: ["se", "16", "pro-max", "duo-outer"])
    func whiteHasTheSpecsColorsAtInvisiblesPlaces(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name }), look = buildLook(phone), scale: CGFloat = 3
        let s = darkModePhone(sel: 1)
        let white = try pixels(buildShot(with(.white, s), phone, scale: scale), scale)
        let invisible = try pixels(buildShot(with(.invisible, s), phone, scale: scale), scale)
        // One flat color: the sides, the bottom, and between the screen and the wheel.
        let gap = (look.screen.maxY + look.wheel.minY) / 2
        for (x, y) in [(2, phone.size.height / 2), (phone.size.width - 2, 40), (phone.size.width / 2, gap), (30, phone.size.height - 4)] {
            #expect(white.at(x, y) == [0xf8, 0xf8, 0xf9], "\(name) at \(x), \(y): \(white.at(x, y))")
        }
        // The same dark line around the screen.
        let edge = CGPoint(x: look.screen.minX - 2.5, y: look.screen.midY)
        #expect(near(white.at(edge.x, edge.y), 0x0e0e0e) && near(invisible.at(edge.x, edge.y), 0x0e0e0e), "\(name): the border")
        // The ring, 4 points in from its edge, and the button.
        let wheel = look.wheel, button = wheel.width * PhoneLook.buttonShare / 2
        #expect(near(white.at(wheel.midX, wheel.minY + 4), 0xe2e6e8, 2), "\(name): the ring's top")
        #expect(near(white.at(wheel.midX, wheel.maxY - 4), 0xd9dee2, 2), "\(name): the ring's bottom")
        for dy in [-0.8, 0, 0.8] { #expect(near(white.at(wheel.midX, wheel.midY + button * dy), 0xf8f9fa), "\(name): the button at \(dy)") }
        // The wheel and the button begin at the same pixel as Invisible's.
        func firstChange(_ p: Pixels, from: CGFloat, to: CGFloat, by limit: Int) -> Int? {
            let start = p.at(from, wheel.midY)
            return (Int(from * scale)..<Int(to * scale)).first { x in
                zip(p.at(CGFloat(x) / scale + 0.01, wheel.midY), start).contains { abs($0 - $1) > limit }
            }
        }
        let outer = [white, invisible].map { firstChange($0, from: wheel.minX - 4, to: wheel.minX + 4, by: 6) }
        let inner = [white, invisible].map { firstChange($0, from: wheel.midX - button - 5, to: wheel.midX - button + 5, by: 6) }
        for pair in [outer, inner] {
            let (a, b) = (try #require(pair[0]), try #require(pair[1]))
            #expect(abs(a - b) <= 2, "\(name): \(a) and \(b) pixels")  // 2: the button's line is outside its edge
        }
    }

    /// The White body stays white in Dark Mode: around the screen, no pixel changes.
    @Test(arguments: ["se", "pro-max", "duo-outer"])
    func darkModeChangesOnlyTheScreenOnWhite(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name }), s = with(.white, darkModePhone(sel: 1))
        let light = try buildShot(s, phone), dark = try buildShot(s, phone, system: .dark)
        try expectEqual(light, dark, .around(buildScreen(phone)), "white-dark-\(name)")
        #expect(try differing(light, dark, .screen(buildScreen(phone))) > 10_000)
    }

    /// The pressed center is 6 % darker and nothing else on the body moves.
    @Test func aPressMakesTheWhiteCenterDarker() throws {
        let phone = Self.phones[2], wheel = buildLook(phone).wheel, s = with(.white, darkModePhone(sel: 1))
        let down = try pixels(buildShot(s, phone, pressed: .center, scale: 3), 3)
        #expect(near(down.at(wheel.midX, wheel.midY), 0xe9eaeb), "\(down.at(wheel.midX, wheel.midY))")
        #expect(near(down.at(wheel.midX, wheel.minY + 4), 0xe2e6e8, 2), "the ring")
    }

    /// The first run: black until the screen comes on, and then the frame is never lighter than at its end.
    @Test func whiteComesOnWithItsFrame() throws {
        try AppState.$firstRunFadeOn.withValue(true) {
            let phone = Self.phones[2], screen = buildScreen(phone), s = with(.white, FirstHelloSnapshotTests().hello())
            for at in [0.6, 1.5, 1.7, 1.85, 2.0, Opening.end] {
                let shot = try pixels(buildShot(s, phone, time: 100 + at, scale: 3), 3)
                // Silver's frame is pure black, so it shows the line of light alone.
                let silver = try pixels(buildShot(with(.silver, s), phone, time: 100 + at, scale: 3), 3)
                let light = shot.at(6, phone.size.height - 16)[0], frame = shot.at(screen.minX - 2.5, screen.midY)[0]
                let line = silver.at(screen.minX - 2.5, screen.midY)[0]
                let want = 248 * (1 - Opening.cover(at: at))
                #expect(abs(Double(light) - want) <= 2, "at \(at) s: \(light), not \(want)")
                #expect(frame <= line + 15, "at \(at) s the frame is \(frame), the line \(line)")
            }
        }
    }

    @Test(arguments: ["se", "16", "pro-max", "duo-outer"])
    func whitePicturesForTheDesignCheck(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name })
        let main = darkModePhone(sel: 1), now = darkModePhone([.now])
        try saveBuildPicture(main, phone, .white, "main")
        try saveBuildPicture(now, phone, .white, "now")
        try saveBuildPicture(main, phone, .white, "main-dark", system: .dark)
        try saveBuildPicture(now, phone, .white, "now-dark", system: .dark)
        try saveBuildPicture(main, phone, .white, "press-center", pressed: .center)
        let parts = BuildParts.of(.white)
        let menu = leaningPhone(with(.white, main), phone, parts: parts, flat: .phone(parts: parts), pressed: .menu, hold: true) { self.leanPress(.menu, $0) }
        try checkAndSave(buildPicture(menu, phone, scale: 3), phone, .white, "press-menu")
        try saveBuildPicture(bodyMenu(.white, [.bodies], on: .build(.white)), phone, .white, "body-list")
    }

    /// Custom on a White shell: the White device, with the wheel that the same color has on Invisible.
    @Test(arguments: ["pro-max", "duo-outer"])
    func aCustomWheelOnAWhiteShell(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name }), wheel = buildLook(phone).wheel
        for (color, code) in [("black", 0x242424), ("white", 0xffffff), ("red", 0xa11d1a)] as [(String, UInt32)] {
            func state(_ shell: BodyShell) throws -> AppState {
                try bodyMenu(.custom, custom: CustomBody(shell: shell, wheel: BodyColor(code: code)), [.bodies, .customBody], on: .customShell)
            }
            let onWhite = try buildShot(state(.white), phone, scale: 3)
            try checkAndSave(onWhite, phone, .white, "custom-\(color)-wheel")
            let (a, b) = (try pixels(onWhite, 3), try pixels(buildShot(state(.invisible), phone, scale: 3), 3))
            for dy in [0.1, 0.25, 0.9] {  // on the ring, on its middle line, and clear of the marks' ends
                let y = wheel.minY + wheel.height * dy, x = wheel.midX + wheel.width * 0.2
                #expect(a.at(x, y) == b.at(x, y), "\(name) \(color) at \(dy): \(a.at(x, y)), not \(b.at(x, y))")
            }
            #expect(near(a.at(wheel.midX, wheel.midY), 0xf8f9fa) && a.at(3, phone.size.height / 2) == [0xf8, 0xf8, 0xf9])
            // For the report: the edge of the wheel at its top, from the body inward.
            let edge = stride(from: -1.0, through: 2.0, by: 1.0 / 3).map { a.at(wheel.midX, wheel.minY + $0 + 0.1)[0] }
            print("white shell, \(color) wheel, \(name), top edge: \(edge)")
        }
    }
}
