import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-226 (Jason 21:31 JST 12-14): Keep Screen On's dark state on the iPhone. The screen, and
/// only the screen, through the lock card's formula (`LockDim`). Real-size pictures (2x and 1x)
/// of the SE and the Pro Max for Designer 2's MATCH: `phone-<phone>-cla226-dark-<screen>-<white|blue>.png`.
extension PocketSnapshotTests {
    /// The phone's library with a long title, so Now Playing's title scrolls.
    func darkLibrary(_ glass: ScreenGlass) -> AppState {
        var s = phoneLibrary()
        s.screenGlass = glass
        s.library[0].tracks[1].title = "A Very Long Song Title That Does Not Fit On One Line"
        s.current = TrackRef(playlist: s.library[0].id, track: s.library[0].tracks[1].id)
        s.isPlaying = true
        s.t = 42
        return s
    }

    /// As `renderPhone`, with no check that the screen is lit: here it is dark. `time` nil: no
    /// fixed time, the path the phone takes (the main menu's covers are platform views there).
    func renderDark(_ state: AppState, _ phone: Phone, _ name: String, artwork: Artwork, time: Double? = 1,
                    scale: Int = Snapshot.scale) throws -> Snapshot {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, artwork)
            .environment(\.animationTime, time)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(scale)
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-\(phone.name)-\(name)\(scale == 1 ? "-1x" : "").png"))
        }
        return Snapshot(bitmap: bitmap)
    }

    /// Codex on #857: on the phone the main menu's covers are platform views (`PanningCover`),
    /// which `ImageRenderer` cannot draw. With no fixed time (the phone's path), the dark copy
    /// still shows the covers, through the formula: the cover's red (217, 89, 51) is (59, 27, 26).
    @Test func theDarkCopyDrawsTheCoversOnThePhonesPath() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        let want = (Int(LockDim.table[217]), Int(LockDim.table[89]), Int(LockDim.table[51]))
        for phone in Self.phones where phone.name != "16" {
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
            for (name, screens) in [("main", [Screen]()), ("playlists", [.playlists])] {
                var s = darkLibrary(.white)
                s.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
                s.backlightDark = true
                let tag = "cla226-dark-live-\(name)"
                let shot = try renderDark(s, phone, tag, artwork: art, time: nil)
                _ = try renderDark(s, phone, tag, artwork: art, time: nil, scale: 1)
                let s2 = Snapshot.scale
                let (w, h) = (Int(phone.size.width) * s2, Int(phone.size.height) * s2)
                let bytes = try #require(shot.bitmap.cgImage.flatMap { K3DRimTests.rgba($0, w, h) })
                // The right half of the screen, where the covers are.
                var checked = 0, red = 0
                let half = look.screen.insetBy(dx: 4, dy: 4)
                for y in stride(from: Int(half.minY) * s2, to: Int(half.maxY) * s2, by: 6) {
                    for x in stride(from: Int(half.midX) * s2, to: Int(half.maxX) * s2, by: 6) {
                        let i = (y * w + x) * 4
                        checked += 1
                        if abs(Int(bytes[i]) - want.0) <= 6, abs(Int(bytes[i + 1]) - want.1) <= 6, abs(Int(bytes[i + 2]) - want.2) <= 6 { red += 1 }
                    }
                }
                #expect(Double(red) / Double(checked) > 0.2, "\(phone.name) \(name): \(red) of \(checked) samples are the dimmed cover")
            }
        }
    }

    /// A cover of red and blue stripes, 8 pixels wide, so a pan of a few points changes pixels.
    static func stripedImage() -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        for x in stride(from: 0, to: 64, by: 8) {
            context?.setFillColor(x % 16 == 0 ? CGColor(srgbRed: 0.85, green: 0.35, blue: 0.2, alpha: 1)
                                              : CGColor(srgbRed: 0.2, green: 0.35, blue: 0.85, alpha: 1))
            context?.fill(CGRect(x: x, y: 0, width: 8, height: 64))
        }
        return context?.makeImage()
    }

    /// The main menu panel's dark copy, drawn now, held at `held` or moving with the clock (nil).
    func darkPanel(_ tracks: [ClasifyCore.Track], art: Artwork, held: Double?, scale: CGFloat, name: String?) throws -> [UInt8] {
        var environment = EnvironmentValues()
        environment.artwork = art
        environment.pocketMeasures = .phone
        let size = CGSize(width: 150, height: 225)
        let image = try #require(DarkScreen<MainArt>.dimmed(MainArt(tracks: tracks), environment, size: size, scale: scale, held: held))
        if let name, let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-\(name)\(scale == 1 ? "-1x" : "").png"))
        }
        return try #require(K3DRimTests.rgba(image, Int(size.width * scale), Int(size.height * scale)))
    }

    /// CLA-226 (Jason 01:23 JST 12-15: "should split view panning also stop when dark? i see it
    /// jumping at 1hz"): while dark, the main menu's cover holds still. Two dark copies drawn one
    /// second apart are the same, pixel for pixel; without the hold the cover has moved.
    /// Pictures: `phone-cla226-dark-cover-held-0s` and `-1s`, at 2x and 1x.
    /// It waits with `Thread.sleep`, not `Task.sleep`: an await would let other tests on the main
    /// actor draw a live main menu, which sets `MainArt.liveStart` in the middle of this test.
    @Test func theDarkMainMenuCoverHoldsStill() throws {
        let stripes = try #require(Self.stripedImage())
        let art = Artwork { _ in stripes }
        let tracks = Array(phoneLibrary().library[0].tracks.prefix(3))
        let before = MainArt.liveStart
        defer { MainArt.liveStart = before }
        let darkAt = Date.timeIntervalSinceReferenceDate
        MainArt.liveStart = darkAt - 3  // the main menu showed for 3 s, its first cover is panning
        let held0 = try darkPanel(tracks, art: art, held: darkAt, scale: 2, name: "cla226-dark-cover-held-0s")
        _ = try darkPanel(tracks, art: art, held: darkAt, scale: 1, name: "cla226-dark-cover-held-0s")
        let free0 = try darkPanel(tracks, art: art, held: nil, scale: 2, name: nil)
        Thread.sleep(forTimeInterval: 1)
        let held1 = try darkPanel(tracks, art: art, held: darkAt, scale: 2, name: "cla226-dark-cover-held-1s")
        _ = try darkPanel(tracks, art: art, held: darkAt, scale: 1, name: "cla226-dark-cover-held-1s")
        let free1 = try darkPanel(tracks, art: art, held: nil, scale: 2, name: nil)
        #expect(held0 == held1, "the held cover moved")
        #expect(free0 != free1, "with no hold the cover should pan in 1 s, so the test would prove nothing")
    }

    /// The screens Jason asked about: Now Playing, a menu, a list, Cover Flow and its song panel.
    func darkScreens(_ s: AppState) -> [(String, [Screen], Int)] {
        [("now", [.now], 0), ("main", [], 1), ("list", [.playlists, .tracks(playlist: s.library[0].id)], 1),
         ("cover-flow", [.coverFlow], 2), ("cover-flow-panel", [.coverFlow, .albumPanel(album: "applemusic:album:1")], 0)]
    }

    /// Each screen drawn dark is the lit screen through the formula, pixel by pixel: the copy
    /// that `ImageRenderer` draws for the dark look is the same picture as the screen in the
    /// phone. The body and the wheel do not change.
    @Test func theDarkScreenIsTheLitScreenThroughTheFormula() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        for phone in Self.phones where phone.name != "16" {
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
            for glass in [ScreenGlass.white, .blue] {
                let base = darkLibrary(glass)
                for (name, screens, sel) in darkScreens(base) {
                    var lit = base
                    lit.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
                    lit.top.sel = sel
                    var dark = lit
                    dark.backlightDark = true
                    let tag = "cla226-dark-\(name)-\(glass.rawValue.lowercased())"
                    let a = try renderPhone(lit, phone, "cla226-lit-\(name)-\(glass.rawValue.lowercased())", artwork: art)
                    let b = try renderDark(dark, phone, tag, artwork: art)
                    try savePhone1x(dark, phone, tag, artwork: art)
                    // Both pictures as plain sRGB bytes, read pixel by pixel at the 2x scale.
                    let s2 = Snapshot.scale
                    let (w, h) = (Int(phone.size.width) * s2, Int(phone.size.height) * s2)
                    let litBytes = try #require(a.bitmap.cgImage.flatMap { K3DRimTests.rgba($0, w, h) })
                    let darkBytes = try #require(b.bitmap.cgImage.flatMap { K3DRimTests.rgba($0, w, h) })
                    var checked = 0, off = 0, worst = 0, sample = ""
                    // 3 points in from the screen's edge: the copy lies on the screen at a part
                    // of a pixel (SE 20.8 points), so its edge pixels are mixed with the body.
                    let screen = look.screen.insetBy(dx: 3, dy: 3)
                    for y in stride(from: Int(screen.minY) * s2, to: Int(screen.maxY) * s2, by: 5) {
                        for x in stride(from: Int(screen.minX) * s2, to: Int(screen.maxX) * s2, by: 5) {
                            let i = (y * w + x) * 4
                            var gap = 0
                            for c in 0..<3 { gap = max(gap, abs(Int(darkBytes[i + c]) - Int(LockDim.table[Int(litBytes[i + c])]))) }
                            checked += 1
                            if gap > worst {
                                worst = gap
                                sample = "lit \(litBytes[i..<i + 3].map { $0 }) dark \(darkBytes[i..<i + 3].map { $0 }) at \(x), \(y)"
                            }
                            if gap > 12 { off += 1 }
                        }
                    }
                    // The copy lies on the screen at a part of a pixel, so text and line edges
                    // move by under a pixel: a few edge pixels differ; the rest is the formula.
                    #expect(Double(off) / Double(checked) < 0.02, "\(phone.name) \(tag): \(off) of \(checked) off, worst \(worst): \(sample)")
                    // The body beside the screen and the wheel do not change.
                    for (x, y) in [(2, Int(look.screen.midY)), (Int(look.wheel.midX), Int(look.wheel.midY)),
                                   (Int(look.wheel.minX) + 6, Int(look.wheel.midY))] {
                        #expect(a.rgb(x, y) == b.rgb(x, y), "\(phone.name) \(tag): body at \(x), \(y)")
                    }
                }
            }
        }
    }

    /// The dark copy's cost at the Pro Max's real scale (3x): drawing the screen again and the
    /// formula's pass. It runs once a second while dark, never on a touch.
    @Test func theDarkCopyCostIsMeasured() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        var s = darkLibrary(.white)
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        var env = EnvironmentValues()
        env.pocketMeasures = .phone
        let screen = PocketScreen(state: s, input: { _ in }, bezel: false)
        func ms(_ d: Duration) -> Double { Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000 }
        var whole: [Double] = [], draw: [Double] = [], pass: [Double] = []
        for _ in 0..<5 {
            let start = ContinuousClock.now
            let image = DarkScreen<PocketScreen>.dimmed(screen, env, size: look.screen.size, scale: 3)
            whole.append(ms(ContinuousClock.now - start))
            #expect(image?.width == Int((look.screen.width * 3).rounded(.up)))
            // The two parts: drawing the screen again (on the main thread), then the formula's pass.
            let renderer = ImageRenderer(content: screen.environment(\.self, env).frame(width: look.screen.width, height: look.screen.height))
            renderer.scale = 3
            let drawStart = ContinuousClock.now
            let copy = try #require(renderer.cgImage)
            draw.append(ms(ContinuousClock.now - drawStart))
            let passStart = ContinuousClock.now
            _ = LockDim.image(copy)
            pass.append(ms(ContinuousClock.now - passStart))
        }
        func median(_ v: [Double]) -> String { String(format: "%.1f", v.sorted()[v.count / 2]) }
        print("CLA-226 dark copy, Pro Max 3x (test build): median \(median(whole)) ms; draw \(median(draw)) ms, formula pass \(median(pass)) ms")
        #expect(whole.sorted()[2] < 1000)
    }

    /// #1267 way B (Builder 4's read of #1329): the inner album screen drawn turned has a global
    /// box with its sides swapped; its dark copy keeps the display's 3 pixels a point.
    @Test func theDarkCopyOfATurnedScreenKeepsTheDisplayScale() {
        let turned = DarkScreen<Color>.grid(CGRect(x: 0, y: 0, width: 669, height: 951), size: CGSize(width: 951, height: 669), scale: 3)
        #expect(abs(turned.pixels - 3) < 0.0001)
        let upright = DarkScreen<Color>.grid(CGRect(x: 0, y: 0, width: 951, height: 669), size: CGSize(width: 951, height: 669), scale: 3)
        #expect(abs(upright.pixels - 3) < 0.0001)
        // The phone body's screen, scaled up 1.3 (`PhoneBody`): as before.
        let scaled = DarkScreen<Color>.grid(CGRect(x: 0, y: 0, width: 260, height: 195), size: CGSize(width: 200, height: 150), scale: 3)
        #expect(abs(scaled.pixels - 3.9) < 0.0001)
    }
}
