import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-455 (Jason "Build it" 15:03 JST 12-31, spec hold-switch/spec.md): the title bar's padlock
/// while the iPhone's hold switch is on. Pictures for Designer 3's MATCH:
/// `phone-<phone>-cla455-<case>-<glass>-s<scale>.png`, and Settings > Controls with the Hold Switch
/// row on Show and on Hide (`row-show`, `row-hide`).
extension PocketSnapshotTests {
    func holdPhone(_ glass: ScreenGlass, hold: Bool = true, playing: Bool = true, offline: Bool = false) -> AppState {
        var s = phoneLibrary()
        s.stack = [Frame(screen: .main)]
        s.phoneLook = glass
        s.hold = hold
        s.battery = Battery(level: 0.8, charging: false, onPower: false)
        s.offlineSetting = offline
        if !playing { s.current = nil; s.isPlaying = false }
        return s
    }

    /// Settings > Controls with the Hold Switch row selected, hold off.
    func holdRow(_ glass: ScreenGlass, shown: Bool) throws -> AppState {
        var s = holdPhone(glass, hold: false)
        s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .settingsGroup(.wheel))]
        s.holdSwitchShown = shown
        s.top.sel = try #require(s.rows(for: s.top).firstIndex(of: .holdSwitch))
        return s
    }

    /// The mark alone at 8 pixels a point: its box, and the spec's colors at both ends of the body.
    @Test func thePadlockHasTheSpecsSizeAndColors() throws {
        #expect(HoldMark.size == CGSize(width: 7.5, height: 10.06))
        for (look, palette, top, bottom) in [("light", PocketPalette.white, 0x4d5567, 0x1d2436), ("dark", PocketPalette.dark, 0xe6e8ec, 0xb4bac4)] {
            let scale = 8.0
            let renderer = ImageRenderer(content: HoldMark(touches: 0).environment(\.pocketPalette, palette)
                .padding(2).background(look == "dark" ? Color.black : Color.white))
            renderer.scale = scale
            let image = try #require(renderer.cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
               let png = bitmap.representation(using: .png, properties: [:]) {
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("cla455-mark-alone-\(look)-s8.png"))
            }
            // A point of the mock's box, in the picture.
            func close(_ x: Double, _ y: Double, _ hex: Int) throws -> Bool {
                let px = Int((2 + x * 7.5 / 8.2) * scale), py = Int((2 - 0.45 + y * 10.06 / 11) * scale)
                let c = try srgbPixel(image, px, py)  // `colorAt` reads the renderer's own color space
                let got = [c.r, c.g, c.b]
                let want = [hex >> 16 & 255, hex >> 8 & 255, hex & 255]
                print("CLA-455 mark \(look) at \(x), \(y): \(got), want \(want)")
                return zip(got, want).allSatisfy { abs($0 - $1) <= 8 }
            }
            #expect(try close(4.1, 5.3, top), "\(look): the body's top")
            #expect(try close(4.1, 10.8, bottom), "\(look): the body's bottom")
            let ground = look == "dark" ? 0x000000 : 0xffffff
            #expect(try close(4.1, 3.4, ground), "\(look): inside the bow")
            #expect(try !close(4.1, 0.7, ground), "\(look): the bow's top")
        }
    }

    /// Hold on changes only the padlock's own pixels: the title, the airplane, the play mark and the
    /// battery keep their places. Off, and on the Mac, nothing shows.
    @Test func thePadlockShowsOnlyOnHoldAndMovesNothing() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        for glass in [ScreenGlass.white, .dark] {
            for (playing, offline) in [(true, false), (false, false), (true, true), (false, true)] {
                let off = try renderDark(holdPhone(glass, hold: false, playing: playing, offline: offline), phone, "cla455-probe", artwork: .none).bitmap
                let on = try renderDark(holdPhone(glass, playing: playing, offline: offline), phone, "cla455-probe", artwork: .none).bitmap
                var xs: [Int] = [], ys: [Int] = []
                for y in Int(look.screen.minY * 2)..<Int((look.screen.minY + 19 * look.scale) * 2) {
                    for x in Int(look.screen.minX * 2)..<Int(look.screen.maxX * 2) {
                        let a = off.colorAt(x: x, y: y) ?? .clear, b = on.colorAt(x: x, y: y) ?? .clear
                        let gap = max(abs(a.redComponent - b.redComponent), abs(a.greenComponent - b.greenComponent),
                                      abs(a.blueComponent - b.blueComponent))
                        if gap > 0.04 { xs.append(x); ys.append(y) }
                    }
                }
                let wide = Double((xs.max() ?? 0) - (xs.min() ?? 0) + 1) / 2 / look.scale
                let high = Double((ys.max() ?? 0) - (ys.min() ?? 0) + 1) / 2 / look.scale
                print("CLA-455 hold on, \(glass), playing \(playing), offline \(offline): \(xs.count) px differ, \(wide) x \(high) units")
                #expect(abs(wide - 7.5) < 0.8 && abs(high - 10.06) < 0.8, "only the padlock differs: \(wide) x \(high)")
            }
        }
        // The Mac has no hold switch: the same picture with the state on.
        var mac = emptyPhone([.main], platform: .mac)
        let before = try render(mac, "cla455-mac-off").bitmap.representation(using: .png, properties: [:])
        mac.hold = true
        #expect(try render(mac, "cla455-mac-on").bitmap.representation(using: .png, properties: [:]) == before)
    }

    /// Designer 3's MATCH: the main menu with and without the play mark, and offline, on each size.
    @Test func thePadlocksPicturesForTheDesignCheck() throws {
        for phone in Self.phones {
            for glass in [ScreenGlass.white, .dark] {
                let cases = [("play", holdPhone(glass)), ("no-play", holdPhone(glass, playing: false)),
                             ("offline", holdPhone(glass, offline: true)), ("row-show", try holdRow(glass, shown: true)),
                             ("row-hide", try holdRow(glass, shown: false))]
                for (name, state) in cases {
                    for scale in [3, 2, 1] {
                        _ = try renderDark(state, phone, "cla455-\(name)-\(glass)-s\(scale)", artwork: .none, scale: scale)
                    }
                }
            }
        }
    }
}

@Suite(.serialized, .windowTurn) @MainActor struct HoldBlinkTests {
    /// 1 at rest, 0 in the middle, 1 at the end; the same for the next blink.
    @Test func oneBlinkGoesOutAndBack() {
        for start in [0.0, 1, 7] {
            #expect(HoldBlink.opacity(start) == 1)
            #expect(abs(HoldBlink.opacity(start + 1.0 / 6) - 0.5) < 0.001)
            #expect(HoldBlink.opacity(start + 0.5) == 0)
            #expect(abs(HoldBlink.opacity(start + 5.0 / 6) - 0.5) < 0.001)
        }
    }

    @Observable final class Model { var touches = 3 }

    struct Rig: View {
        let model: Model
        var body: some View {
            HoldMark(touches: model.touches, blinkLength: 2).scaleEffect(8).frame(width: 100, height: 120).background(Color.white)
        }
    }

    /// The body's darkness in the window now: 0 (white) to 1.
    static func ink(_ image: CGImage) -> Double {
        let grey = CoverEdgeTests.Grey(image)
        // The scaled body's middle: under the mark's middle by 2.5 of its points.
        return 1 - grey[grey.width / 2, grey.height / 2 + Int(20 * Double(grey.height) / 120)] / 255
    }

    /// In a real window: a touch takes the padlock away and brings it back once. A touch while the
    /// blink runs starts no new one; the next touch after it blinks again. A fall gives nothing.
    @Test func aTouchBlinksThePadlockOnce() async throws {
        let model = Model()
        let window = TestWindow.open(size: CGSize(width: 100, height: 120), Rig(model: model))
        defer { window.close() }
        try await BrightnessFadeTests.wait(0.5)
        let rest = Self.ink(try #require(CoverEdgeTests.windowImage(window)))
        #expect(rest > 0.5, "the padlock at rest: \(rest)")
        func parts(until: Double, _ change: () -> Void) async throws -> [Double] {
            let seen = try await BrightnessFadeTests.samples(window, until: until, change: change)
            let parts = seen.map { Self.ink($0.image) / rest }
            print("CLA-455 blink: " + zip(seen, parts).map { String(format: "%.2f s %.2f", $0.elapsed, $1) }.joined(separator: ", "))
            return parts
        }
        func blinks(_ parts: [Double]) -> Int {
            let out = parts.map { $0 < 0.5 }
            return zip([false] + out, out).filter { !$0 && $1 }.count
        }
        let first = try await parts(until: 4.5) {
            model.touches += 1
            Task { @MainActor in
                try await BrightnessFadeTests.wait(1)
                model.touches += 1  // half way through the 2 s blink
            }
        }
        #expect(model.touches == 5)
        #expect(first.contains { $0 < 0.1 } && (first.last ?? 0) > 0.95 && blinks(first) == 1, "out and back, once")
        let next = try await parts(until: 2.8) { model.touches += 1 }
        #expect(blinks(next) == 1 && (next.last ?? 0) > 0.95, "the next touch blinks again")
        let calm = try await parts(until: 1.2) { model.touches = 0 }
        #expect(calm.allSatisfy { $0 > 0.95 }, "no blink on a fall")
    }
}
