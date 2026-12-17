import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-360 (Jason "ok" 14:46 JST 12-17): the iPhone's Brightness setting dims the drawn screen,
/// every pixel x `screenDim` in sRGB, as the mock's CSS `brightness()`. The body and the wheel
/// stay. Real-size pictures (2x and 1x, SE and Pro Max) for Designer 2's MATCH:
/// `phone-<phone>-cla360-<state>.png` (`-1x` for 1x).
extension PocketSnapshotTests {
    /// The sRGB bytes of a bitmap at pixel `x`, `y`.
    func srgb(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> [Int] {
        let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .clear
        return [c.redComponent, c.greenComponent, c.blueComponent].map { Int(($0 * 255).rounded()) }
    }

    /// The bytes of a bitmap at pixel `x`, `y` in its own color space, the one it was drawn and
    /// blended in. `ImageRenderer.cgImage` on the Mac is not sRGB (run on 2634841: a blend there
    /// read back as sRGB is up to 19 levels from x f, as a gamma 1.8 space gives).
    func own(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> [Int] {
        let c = bitmap.colorAt(x: x, y: y) ?? .clear
        return [c.redComponent, c.greenComponent, c.blueComponent].map { Int(($0 * 255).rounded()) }
    }

    /// `view` drawn by SwiftUI into an 8-bit sRGB context, so every blend happens in sRGB, as on
    /// the iPhone, whose screen is drawn and blended in sRGB (the mock's CSS `brightness()` too).
    func renderInSRGB(_ view: some View, scale: CGFloat) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view)
        var image: CGImage?
        renderer.render { size, draw in
            let (w, h) = (Int((size.width * scale).rounded()), Int((size.height * scale).rounded()))
            guard let context = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return }
            context.scaleBy(x: scale, y: scale)
            draw(context)
            image = context.makeImage()
        }
        return NSBitmapImageRep(cgImage: try #require(image))
    }

    /// The black overlay at 1 − f is each pixel x f, within one level: gradients, a picture, text
    /// and the glass's white. At full it draws nothing.
    @Test func theDimIsEachPixelTimesTheFactor() throws {
        let picture = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let sample = VStack(spacing: 0) {
            LinearGradient.vertical(.white, Color(hex: 0xc9d2db)).frame(height: 20)
            LinearGradient(colors: [Color(hex: 0x1879cf), Color(hex: 0x27aaf1), .white], startPoint: .leading, endPoint: .trailing).frame(height: 20)
            Image(decorative: picture, scale: 1).resizable().frame(height: 20)
            Text("Brightness Now Playing").font(.helvetica(11.7, bold: true)).foregroundStyle(.black).frame(height: 20)
            SoftBar(fraction: 0.6).frame(height: 20)
        }
        .frame(width: 120, height: 100)
        .background(Color.white)
        func render(_ dim: Double?) throws -> NSBitmapImageRep {
            try renderInSRGB(sample.overlay { if let dim { ScreenDim(dim: dim) } }, scale: 2)
        }
        let plain = try render(nil)
        let full = try render(1)
        for f in [0.7, 0.4] {
            let dimmed = try render(f)
            var worst = 0
            for y in stride(from: 0, to: plain.pixelsHigh, by: 3) {
                for x in stride(from: 0, to: plain.pixelsWide, by: 3) {
                    let want = srgb(plain, x, y).map { Int((Double($0) * f).rounded()) }
                    let got = srgb(dimmed, x, y)
                    worst = max(worst, zip(want, got).map { abs($0 - $1) }.max() ?? 0)
                }
            }
            #expect(worst <= 1, "f \(f): a pixel is \(worst) levels from x f")
        }
        #expect(plain.representation(using: .png, properties: [:]) == full.representation(using: .png, properties: [:]),
                "full draws nothing")
    }

    /// The whole phone at 50 (f 0.7): every screen pixel of each screen is the full one x 0.7, the
    /// toast and the covers too; the body beside the screen and the wheel stay as they are. Read in
    /// the picture's own space, where `ImageRenderer` blended (sRGB: `theDimIsEachPixelTimesTheFactor`).
    /// The Brightness screen itself is not here: its bar shows the level, so it differs by design
    /// (its pictures are in `brightnessPicturesForTheDesignCheck`).
    @Test func theWholeDrawnScreenDimsAndTheBodyStays() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        var screens: [(String, AppState)] = []
        func add(_ name: String, _ stack: [Screen], _ change: (inout AppState) -> Void = { _ in }) {
            var s = phoneLibrary()
            s.stack = stack.map { Frame(screen: $0) }
            change(&s)
            screens.append((name, s))
        }
        add("main", [.main])
        add("albums", [.main, .albums])
        add("now", [.main, .now])
        add("now-toast", [.main, .now]) { $0.toast = "That song can’t play here"; $0.toastUntil = .infinity }
        add("now-volume", [.main, .now]) { $0.overlayUntil = .infinity }
        add("cover-flow", [.main, .coverFlow])
        add("settings", [.main, .settings])
        add("hello", [.hello])
        let phone = Self.phones[2]
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        for (name, state) in screens {
            var half = state
            half.brightness = 50
            let full = try renderDark(state, phone, "cla360-check-\(name)-full", artwork: art).bitmap
            let dim = try renderDark(half, phone, "cla360-check-\(name)-50", artwork: art).bitmap
            let s2 = CGFloat(Snapshot.scale)
            var worst = 0
            for y in stride(from: look.screen.minY + 3, to: look.screen.maxY - 3, by: 5) {
                for x in stride(from: look.screen.minX + 3, to: look.screen.maxX - 3, by: 5) {
                    let (px, py) = (Int(x * s2), Int(y * s2))
                    let want = own(full, px, py).map { Int((Double($0) * 0.7).rounded()) }
                    worst = max(worst, zip(want, own(dim, px, py)).map { abs($0 - $1) }.max() ?? 0)
                }
            }
            #expect(worst <= 2, "\(name): a screen pixel is \(worst) levels from x 0.7 in \(full.colorSpace.localizedName ?? "?")")
            for (x, y) in [(CGFloat(2), look.screen.midY), (look.wheel.midX, look.wheel.midY), (look.wheel.minX + 4, look.wheel.midY)] {
                let (px, py) = (Int(x * s2), Int(y * s2))
                #expect(srgb(full, px, py) == srgb(dim, px, py), "\(name): the body and the wheel stay")
            }
        }
    }

    /// Designer 2's MATCH (spec states 1-5), 2x and 1x, SE and Pro Max.
    @Test func brightnessPicturesForTheDesignCheck() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        func state(_ stack: [Screen], _ level: Int, glass: ScreenGlass = .white, _ change: (inout AppState) -> Void = { _ in }) -> AppState {
            var s = phoneLibrary()
            s.screenGlass = glass
            s.stack = stack.map { Frame(screen: $0) }
            s.brightness = level
            change(&s)
            return s
        }
        let brightness: [Screen] = [.main, .settings, .brightness]
        let pictures: [(String, AppState)] = [
            ("screen-100-white", state(brightness, 100)),
            ("screen-50-white", state(brightness, 50)),
            ("screen-0-white", state(brightness, 0)),
            ("screen-50-blue", state(brightness, 50, glass: .blue)),
            ("now-50", state([.main, .now], 50)),
            ("albums-50", state([.main, .albums], 50)),
            ("cover-flow-50", state([.main, .coverFlow], 50)),
            ("song-panel-50", state([.main, .coverFlow, .albumPanel(album: "applemusic:album:2")], 50)),
            ("settings-50", state([.main, .settings], 50) { $0.top.sel = $0.rows(for: $0.top).firstIndex(of: .brightness) ?? 0 }),
            ("dark-50", state([.main, .now], 50) { $0.keepScreenOn = true; $0.backlightDark = true }),
            ("dark-100", state([.main, .now], 100) { $0.keepScreenOn = true; $0.backlightDark = true }),
            ("loading-50", state([.main, .albums], 50) { $0.loadedTracks = []; $0.stack[1].loading = true }),
            ("toast-50", state([.main, .now], 50) { $0.toast = "You’re offline right now"; $0.toastUntil = .infinity }),
            ("volume-50", state([.main, .now], 50) { $0.overlayUntil = .infinity }),
            ("hello-50", state([.hello], 50)),
        ]
        for phone in Self.phones where phone.name != "16" {
            for (name, s) in pictures {
                for scale in [2, 1] { _ = try renderDark(s, phone, "cla360-\(name)", artwork: art, scale: scale) }
            }
        }
    }
}
