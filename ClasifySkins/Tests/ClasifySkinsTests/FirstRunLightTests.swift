import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// iPhone first run version 2, spec section 3 (mock chip 6, `mock-chip6-app.js`: `paint`,
/// `__breath`, `__ring`, `PTW`, `hint`): the cool white light behind the center button, its soft
/// wrap on the button edge, the breath, and the Play hint on the main menu. Look only.
@Suite @MainActor struct FirstRunLightTests {
    func close(_ a: Double, _ b: Double, _ e: Double = 0.001) -> Bool { abs(a - b) < e }

    /// `__breath`: 4.3 s, 1.7 s in and 2.6 s out, both cosine eased; 0 before the start.
    @Test func theBreathIsFourPointThreeSecondsInAndOut() {
        #expect(FirstRunLight.period == 4.3)
        #expect(FirstRunLight.breath(-1) == 0 && close(FirstRunLight.breath(0), 0))
        #expect(close(FirstRunLight.breath(0.85), 0.5) && close(FirstRunLight.breath(1.7), 1))
        #expect(close(FirstRunLight.breath(1.7 + 1.3), 0.5) && close(FirstRunLight.breath(4.3), 0))
        #expect(close(FirstRunLight.breath(4.3 + 0.85), 0.5))
        // Smooth: no jump at the top or at the turn of the period.
        for t in stride(from: 0.0, to: 8.6, by: 1.0 / 240) {
            #expect(abs(FirstRunLight.breath(t + 1.0 / 240) - FirstRunLight.breath(t)) < 0.01)
        }
    }

    /// `paint`: alpha = exp(-max(0, r - 38.5) / 5.6) x (1 - smoothstep((r - 50) / 15)), 0 from
    /// r 65 (mock points from the button centre, button 80.325).
    @Test func theLightFallsOffInOneSmoothCurveToZeroAt65() {
        #expect(close(FirstRunLight.alpha(r: 38.5), 1) && close(FirstRunLight.alpha(r: 30), 1))
        #expect(close(FirstRunLight.alpha(r: 44.1), exp(-1)))
        #expect(close(FirstRunLight.alpha(r: 57.5), exp(-19 / 5.6) * 0.5))
        #expect(FirstRunLight.alpha(r: 65) == 0 && FirstRunLight.alpha(r: 80) == 0)
        var last = 1.0
        for i in 0...300 {
            let a = FirstRunLight.alpha(r: 38.5 + Double(i) * 0.1)
            #expect(a <= last)
            last = a
        }
    }

    /// `__ring`: light opacity .42 + .58 v and reach .955 + .085 v, wrap .4 + .6 v; a .6 s fade
    /// in multiplies both. The Play hint (`hint`): (.3 + .7 v) x the same fade in.
    @Test func theBreathDrivesOpacityAndReachOnly() {
        let low = FirstRunLight.center(at: 0)
        #expect(close(low.light, 0) && close(low.wrap, 0) && close(low.reach, 0.955))
        let top = FirstRunLight.center(at: 1.7)  // the first top: the fade in is done
        #expect(close(top.light, 1) && close(top.reach, 1.04) && close(top.wrap, 1))
        #expect(close(FirstRunLight.center(at: 0.3).light, 0.5 * (0.42 + 0.58 * FirstRunLight.breath(0.3))))
        let quiet = FirstRunLight.center(at: 4.3)
        #expect(close(quiet.light, 0.42) && close(quiet.reach, 0.955) && close(quiet.wrap, 0.4))
        #expect(close(FirstRunLight.play(at: 0.3), 0.5 * (0.3 + 0.7 * FirstRunLight.breath(0.3))))
        #expect(close(FirstRunLight.play(at: 1.7), 1) && close(FirstRunLight.play(at: 4.3), 0.3))
        #expect(FirstRunLight.wrapStops.map { $0.0 } == [0.8, 0.9, 0.97, 1] && FirstRunLight.wrapStops.map { $0.1 } == [0, 0.06, 0.2, 0.34])
    }

    /// The light is drawn once, at a fixed radius: one image for all frames. Boosted 4x, its
    /// profile out from the button edge falls with no ring (no rise above 1 level), and it is 0
    /// from r 65.
    @Test func theLightImageHasNoRingAt4xContrast() throws {
        let scale = 3.0
        let image = try #require(FirstRunLight.image(button: 40, scale: scale))
        let bitmap = NSBitmapImageRep(cgImage: image)
        let n = bitmap.pixelsWide, mid = Double(n) / 2
        #expect(n == Int((2 * 65 * 40 / FirstRunLight.mockButton * scale).rounded(.up)))
        // Mean alpha per ring of half a pixel, boosted 4x, from the button edge out.
        var sums = [Double](repeating: 0, count: n), counts = [Double](repeating: 0, count: n)
        for y in 0..<n {
            for x in 0..<n {
                let r = hypot(Double(x) + 0.5 - mid, Double(y) + 0.5 - mid)
                let bin = Int(r * 2)
                guard bin < n else { continue }
                sums[bin] += Double(bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) * 255 * 4
                counts[bin] += 1
            }
        }
        let edge = Int(40 * scale * 2), end = Int(65 * 40 / FirstRunLight.mockButton * scale * 2)
        var last = Double.infinity
        for bin in edge..<min(end, n) where counts[bin] > 0 {
            let level = sums[bin] / counts[bin]
            #expect(level <= last + 4, "ring at r \(Double(bin) / 2 / scale) pt: \(level) after \(last)")
            last = level
        }
        // 0 beyond r 65 (the corners).
        #expect((bitmap.colorAt(x: 0, y: 0)?.alphaComponent ?? 1) == 0)
    }

    /// Over one breath at 60 fps, no ring of the drawn light steps more than 1 level beyond the
    /// smooth change of the float model in one frame: 8-bit levels must not jump together (a
    /// band). Each ring is the mean of its pixels (0.5 pt wide), so the fine noise of the drawn
    /// light, which moves a little with the reach, does not count; a band does.
    /// Only rings outside the button count: the button covers the light's flat middle.
    @Test func theBreathHasNoStepAboveOneLevelPerFrame() throws {
        let side = 140, radius: CGFloat = 40, k = Double(radius) / FirstRunLight.mockButton
        func blue(_ t: Double) throws -> [UInt8] {
            let view = CenterLight(from: 0, radius: radius).environment(\.animationTime, t)
                .frame(width: CGFloat(side), height: CGFloat(side)).background(Color.black)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            var bytes = [UInt8](repeating: 0, count: side * side * 4)
            let context = try #require(CGContext(data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                                 space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return stride(from: 2, to: bytes.count, by: 4).map { bytes[$0] }  // blue = the light's top channel
        }
        let bins = side  // 0.5 pt rings out to 70 pt
        let ring: [Int] = (0..<side * side).map { i in
            let dx = Double(i % side) + 0.5 - Double(side) / 2, dy = Double(i / side) + 0.5 - Double(side) / 2
            return min(bins - 1, Int((dx * dx + dy * dy).squareRoot() * 2))
        }
        let distance: [Double] = (0..<side * side).map { i in
            let dx = Double(i % side) + 0.5 - Double(side) / 2, dy = Double(i / side) + 0.5 - Double(side) / 2
            return (dx * dx + dy * dy).squareRoot()
        }
        // The model is the drawn light itself (its 8-bit alpha, averaged over every pixel at
        // the same distance so its fine noise cancels, joined straight as a resample does), so
        // the 8-bit image and its knee at r 38.5 count as smooth; only a step the breath adds
        // counts.
        let light = try #require(FirstRunLight.cached(button: radius, scale: 1))
        let width = light.width
        var lightBytes = [UInt8](repeating: 0, count: width * light.height * 4)
        let lightContext = try #require(CGContext(data: &lightBytes, width: width, height: light.height, bitsPerComponent: 8,
                                                  bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        lightContext.draw(light, in: CGRect(x: 0, y: 0, width: width, height: light.height))
        // Quarter-pixel distance bins from the image's centre.
        let binCount = width * 2 + 4
        var binSum = [Double](repeating: 0, count: binCount), binCount2 = binSum
        for y in 0..<light.height {
            for x in 0..<width {
                let dx: Double = Double(x) + 0.5 - Double(width) / 2
                let dy: Double = Double(y) + 0.5 - Double(light.height) / 2
                let bin = min(binCount - 1, Int(((dx * dx + dy * dy).squareRoot() * 4).rounded()))
                binSum[bin] += Double(lightBytes[(y * width + x) * 4 + 3]) / 255
                binCount2[bin] += 1
            }
        }
        var profile: [(Double, Double)] = []
        for bin in 0..<binCount where binCount2[bin] > 0 { profile.append((Double(bin) / 4, binSum[bin] / binCount2[bin])) }
        // Pixels of the drawn light per point of the view (the image is sized 2 x 65 x k points).
        let stretch = Double(width) / (2 * FirstRunLight.end * k)
        // The profile by quarter pixel (bins with no pixel are skipped, so search near `d`).
        var lookup = [Int](repeating: 0, count: binCount + 1)
        var at = 0
        for q in 0...binCount {
            while at + 1 < profile.count && profile[at + 1].0 * 4 <= Double(q) { at += 1 }
            lookup[q] = at
        }
        func drawn(_ d: Double) -> Double {
            guard d > profile[0].0 else { return profile[0].1 }
            let q = Int(d * 4)
            guard q < binCount else { return 0 }
            let i = lookup[q]
            guard i + 1 < profile.count else { return profile[i].1 }
            let (d0, a0) = profile[i], (d1, a1) = profile[i + 1]
            return a0 + (a1 - a0) * (d - d0) / (d1 - d0)
        }
        // Measured and model ring means at `t` (model: light x the drawn alpha at r / reach).
        func rings(_ t: Double) throws -> (measured: [Double], model: [Double]) {
            let pixels = try blue(t), now = FirstRunLight.center(at: t)
            var measured = [Double](repeating: 0, count: bins), model = measured, count = measured
            for i in 0..<pixels.count {
                measured[ring[i]] += Double(pixels[i])
                model[ring[i]] += now.light * drawn(distance[i] / now.reach * stretch) * 255
                count[ring[i]] += 1
            }
            return (zip(measured, count).map { $1 > 0 ? $0 / $1 : 0 }, zip(model, count).map { $1 > 0 ? $0 / $1 : 0 })
        }
        // The whole breath after the fade in.
        var before = try rings(4.3 + 0.6)
        var worst = 0.0, worstRing = 0
        for i in 1...Int(4.3 * 60) {
            let now = try rings(4.3 + 0.6 + Double(i) / 60)
            for b in Int(radius * 2)..<bins {  // what shows: the button covers r < 40
                let step = abs((now.measured[b] - before.measured[b]) - (now.model[b] - before.model[b]))
                if step > worst { (worst, worstRing) = (step, b) }
            }
            before = now
        }
        print("CLA first run v2 breath steps: worst \(worst) levels beyond the model, at r \(Double(worstRing) / 2) pt")
        #expect(worst <= 1, "worst ring step beyond the smooth change: \(worst) levels at r \(Double(worstRing) / 2) pt")
    }

    /// The Play hint's glow has fixed radii: only the white copy's opacity changes.
    @Test func thePlayHintGlowIsFixedAndOnlyItsOpacityBreathes() {
        #expect(FirstRunLight.playShadows.map { $0.blur } == [1.6, 5, 10])
        #expect(FirstRunLight.playShadows.map { $0.opacity } == [0.85, 0.6, 0.3])
    }

    /// CTO review (b, c): the Play glow is drawn once on the CPU as the mock's CSS
    /// `drop-shadow` chain (a Gaussian with deviation = the blur length; measured in Chromium),
    /// not with SwiftUI shadows, whose 8-bit tail showed rings at 4x contrast.
    @Test func theGaussianHasTheCSSDeviation() {
        // One lit pixel: its blur's deviation along the middle row is sigma.
        let n = 101
        var dot = [Double](repeating: 0, count: n * n)
        dot[50 * n + 50] = 1
        let out = FirstRunLight.blurred(dot, width: n, height: n, sigma: 10)
        let row = Array(out[50 * n..<51 * n]), total = row.reduce(0, +)
        var spread = 0.0
        for i in 0..<n { spread += row[i] * Double((i - 50) * (i - 50)) }
        let deviation = (spread / total).squareRoot()
        #expect(abs(deviation - 10) < 0.5)
        #expect(abs(out.reduce(0, +) - 1) < 0.001)  // nothing lost
    }

    /// The Play glow's picture ends in a smooth tail to 0 with no ring: at 4x contrast, going
    /// out from the label, no level rises more than the fine noise (4 x 1 level), and the
    /// picture's edge is 0.
    @Test func thePlayGlowEndsInATailWithNoRing() throws {
        let unit: CGFloat = 1.6, scale: CGFloat = 3
        // A 30 x 12 pt block for the label, in a frame with the glow's room around it.
        let pad = FirstRunLight.playPad(unit: unit)
        let w = Int(((30 + 2 * pad) * scale).rounded(.up)), h = Int(((12 + 2 * pad) * scale).rounded(.up))
        var mask = [Double](repeating: 0, count: w * h)
        for y in 0..<h where abs(Double(y) + 0.5 - Double(h) / 2) < 6 * Double(scale) {
            for x in 0..<w where abs(Double(x) + 0.5 - Double(w) / 2) < 15 * Double(scale) { mask[y * w + x] = 1 }
        }
        let image = try #require(FirstRunLight.playGlow(mask: mask, width: w, height: h, scale: scale, unit: unit))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let context = try #require(CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        // The 9 middle rows' mean, so the fine noise does not count; a ring would.
        let mid = h / 2
        var last = 255.0 * 4
        for x in (w / 2 + Int(15 * scale))..<w {  // from the block's edge out to the frame's edge
            var sum = 0
            for y in mid - 4...mid + 4 { sum += Int(bytes[(y * w + x) * 4 + 3]) }
            let level = Double(sum) / 9 * 4
            #expect(level <= last + 4, "ring at \(x): \(level) after \(last)")
            last = min(last, level)
        }
        #expect(bytes[(mid * w + w - 1) * 4 + 3] == 0)
        #expect(bytes[3] == 0)
    }
}

/// Designer 2's MATCH pictures (spec "MATCH"): Pro Max 1x and 3x, the center hint at breath low
/// and high plus a 4x-contrast crop, and the Play hint low and high. The Mac look is unchanged.
@Suite @MainActor struct FirstRunLightPictures {
    static let proMax = CGSize(width: 440, height: 956)
    static let safe = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)

    func save(_ bitmap: NSBitmapImageRep, _ name: String) throws {
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("first-run-v2-\(name).png"))
        }
    }

    func render(_ state: AppState, at time: Double, scale: Int, _ name: String) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, Self.safe)
            .environment(\.animationTime, time)
            .frame(width: Self.proMax.width, height: Self.proMax.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(scale)
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        try save(bitmap, "\(name)@\(scale)x")
        return bitmap
    }

    /// A square around `c` (160 pt: the wheel's button), contrast x4 (levels times 4, clamped).
    func contrast(_ b: NSBitmapImageRep, around c: CGPoint, scale: Int, side points: Int = 160) throws -> NSBitmapImageRep {
        let image = try #require(b.cgImage)
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!, info = CGImageAlphaInfo.premultipliedLast.rawValue
        let context = try #require(CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                             space: space, bitmapInfo: info))
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let side = points * scale, x0 = Int(c.x) * scale - side / 2, y0 = Int(c.y) * scale - side / 2
        var out = [UInt8](repeating: 255, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let sx = x0 + x, sy = y0 + y  // rows in `bytes` run from the top, as the picture's
                guard sx >= 0, sx < w, sy >= 0, sy < h else { continue }
                for ch in 0..<3 { out[(y * side + x) * 4 + ch] = UInt8(min(255, Int(bytes[(sy * w + sx) * 4 + ch]) * 4)) }
            }
        }
        let made = try #require(CGContext(data: &out, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: space, bitmapInfo: info)?.makeImage())
        return NSBitmapImageRep(cgImage: made)
    }

    @Test func theCenterAndPlayHintPictures() throws {
        try AppState.$firstRunFadeOn.withValue(true) {
            var s = AppState(platform: .phone)
            s.service = .appleMusic
            s.arrived = false
            s.stack = [Frame(screen: .hello)]
            _ = reduce(&s, .arrived, Dependencies(now: { 100 }, random: { _ in 0 }))
            let from = s.helloAt + (s.helloOpens ? FirstHello.opening : 0) + FirstHello.glowAt
            let look = PhoneLook(size: Self.proMax, safe: Self.safe, screenHeight: PocketMeasures.phone.screenHeight)
            let center = CGPoint(x: look.wheel.midX, y: look.wheel.midY)
            for scale in [1, 3] {
                // Breath low (v = 0 after the fade in) and high (v = 1).
                let low = try render(s, at: from + FirstRunLight.period, scale: scale, "center-low")
                let high = try render(s, at: from + FirstRunLight.period + FirstRunLight.breathIn, scale: scale, "center-high")
                if scale == 3 {
                    try save(try contrast(high, around: center, scale: 3), "center-high-contrast4x@3x")
                    try save(try contrast(low, around: center, scale: 3), "center-low-contrast4x@3x")
                }
                // The light shows just outside the button, brighter at the top of the breath.
                func level(_ b: NSBitmapImageRep) -> CGFloat {
                    let c = b.colorAt(x: Int((center.x + look.wheel.width * PhoneLook.buttonShare / 2 + 3) * CGFloat(scale)), y: Int(center.y * CGFloat(scale)))?.usingColorSpace(.sRGB)
                    return c?.brightnessComponent ?? 0
                }
                #expect(level(high) > level(low))
            }
            var menu = AppState(platform: .phone)
            menu.service = .appleMusic
            menu.stack = [Frame(screen: .main)]
            menu.tourOn = true
            menu.hint = .tourPlay  // the main menu Play hint
            menu.hintAt = 200
            // The Play label's spot (`labelSpots` in `phoneBody`).
            let play = CGPoint(x: look.wheel.midX,
                               y: look.wheel.minY + (ClickWheel.size - 17 - 9.6 * ClickWheel.Flat.glyphScale / 2) * look.wheel.width / ClickWheel.size)
            for scale in [1, 3] {
                _ = try render(menu, at: 200 + FirstRunLight.period, scale: scale, "play-low")
                let high = try render(menu, at: 200 + FirstRunLight.period + FirstRunLight.breathIn, scale: scale, "play-high")
                if scale == 3 { try save(try contrast(high, around: play, scale: 3, side: 70), "play-high-contrast4x@3x") }
            }
        }
    }
}

/// Codex on #1017: with Reduce Motion the Play hint holds still at full, as the built glow did.
@Suite struct FirstRunLightReduceMotion {
    @Test func thePlayHintHoldsFullWithReduceMotion() {
        for t in [0.0, 0.3, 1.7, 3.0, 4.3, 9.9] {
            #expect(FirstRunLight.play(at: t, reduceMotion: true) == 1)
            #expect(FirstRunLight.play(at: t, reduceMotion: false) == FirstRunLight.play(at: t))
        }
    }
}

/// CTO review (a): only the first run's Center hint (Hello) and the tour's wheel hints take the
/// new look. Jason (07:27 JST 12-18): the tour's MENU and Next hints get the same light and breath
/// as its Play hint. The Now Playing Play hint and the other hints keep the built look.
@Suite struct FirstRunLightCallSites {
    @Test func theToursPlayNextAndMenuStepsBreathe() {
        for hint in [Hint.tourPlay, .tourNext, .tourMenu] {
            #expect(PocketSkin.hintBreathes(hint), "\(hint)")
        }
        for hint in [Hint.playPause, .next, .menu, .tourMenuBar, .tourTurn] {
            #expect(!PocketSkin.hintBreathes(hint), "\(hint)")
        }
    }

    @Test func onlyHelloTakesTheCenterLight() {
        #expect(PocketSkin.centerLight(on: .hello))
        for screen in [Screen.pay, .color, .pickBody, .main] {
            #expect(!PocketSkin.centerLight(on: screen), "\(screen)")
        }
    }
}


/// The tour's Next hint lights Prev and Next. Their icons have the same size, so the drawn glow
/// is kept per label, not per size: each icon gets the glow of its own shape.
@Suite @MainActor struct HintGlowKeys {
    func bytes(_ image: CGImage?) -> Data? { image?.dataProvider?.data as Data? }

    @Test func prevAndNextOfOneSizeGetTheirOwnGlow() throws {
        let size = CGSize(width: 19.8, height: 10.2)
        let prev = FirstRunLight.playGlow(size: size, unit: 1, scale: 2, key: "prev",
                                          label: IconView(.prev, width: 19.8, height: 10.2))
        let next = FirstRunLight.playGlow(size: size, unit: 1, scale: 2, key: "next",
                                          label: IconView(.next, width: 19.8, height: 10.2))
        let a = try #require(bytes(prev)), b = try #require(bytes(next))
        #expect(a != b)
    }
}

/// Designer 2's MATCH pictures for the tour's MENU and Next hints (Jason 07:27 JST 12-18: the same
/// light and breath as the Play hint): Pro Max 1x and 3x on Now Playing, breath low and high, and
/// a 4x-contrast crop around each label.
extension FirstRunLightPictures {
    @Test func theTourMenuAndNextHintPictures() throws {
        var s = sampleState(platform: .phone)
        s.service = .appleMusic
        if let first = s.library.first, let track = first.tracks.first {
            s.current = TrackRef(playlist: first.id, track: track.id)
        }
        s.isPlaying = true
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        s.tourOn = true
        s.hintAt = 200
        let look = PhoneLook(size: Self.proMax, safe: Self.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let spots = ClickWheel.labelSpots(size: look.wheel.width)
        func spot(_ zone: ClickWheel.Zone) -> CGPoint {
            let p = spots[zone] ?? .zero
            return CGPoint(x: look.wheel.minX + p.x, y: look.wheel.minY + p.y)
        }
        for (hint, name, zones) in [(Hint.tourMenu, "menu", [ClickWheel.Zone.menu]), (.tourNext, "next", [.prev, .next])] {
            s.hint = hint
            for scale in [1, 3] {
                let low = try render(s, at: 200 + FirstRunLight.period, scale: scale, "tour-\(name)-low")
                let high = try render(s, at: 200 + FirstRunLight.period + FirstRunLight.breathIn, scale: scale, "tour-\(name)-high")
                guard scale == 3 else { continue }
                for zone in zones {
                    try save(try contrast(high, around: spot(zone), scale: 3, side: 70), "tour-\(name)-\(zone)-high-contrast4x@3x")
                    try save(try contrast(low, around: spot(zone), scale: 3, side: 70), "tour-\(name)-\(zone)-low-contrast4x@3x")
                }
            }
        }
    }
}

/// Build 129 on Jason's phone (08:32 JST 12-18): the white copy of the tour's MENU hint read
/// "ME…" over the grey MENU. The copy is laid out again by `ImageRenderer` in the on-screen
/// frame; a frame a hair narrower than the text's own width cut the word with an ellipsis. The
/// copy must keep the whole word whatever the frame's width.
@Suite @MainActor struct HintCopyFit {
    static let u: CGFloat = 1.37  // about the Pro Max wheel's points per mock unit
    var menu: some View {
        Text("MENU").font(.helvetica(ClickWheel.Flat.menuSize * Self.u, weight: .bold))
            .tracking(ClickWheel.Flat.menuTracking * Self.u)
    }

    /// The text's own size in points, to 1/3 point.
    func ideal() throws -> CGSize {
        let renderer = ImageRenderer(content: menu)
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return CGSize(width: CGFloat(image.width) / 3, height: CGFloat(image.height) / 3)
    }

    func ink(_ width: CGFloat, _ height: CGFloat) throws -> Double {
        let drawn = try #require(FirstRunLight.labelMask(size: CGSize(width: width, height: height), pad: 4, scale: 3, label: menu))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            let w = drawn.width, h = drawn.height
            var bytes = [UInt8](repeating: 0, count: w * h * 4)
            for i in 0..<w * h {
                let v = UInt8(min(255, drawn.mask[i] * 255)); bytes[i * 4] = v; bytes[i * 4 + 1] = v; bytes[i * 4 + 2] = v; bytes[i * 4 + 3] = 255
            }
            if let image = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                     space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage(),
               let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "hint-copy-menu-%.2fpt@3x.png", width)))
            }
        }
        return drawn.mask.reduce(0, +)
    }

    @Test func theWhiteCopyKeepsTheWholeWordInANarrowerFrame() throws {
        let size = try ideal()
        let whole = try ink(size.width + 4, size.height)
        for less in [1.0 / 3, 1, 3] as [CGFloat] {
            let narrow = try ink(size.width - less, size.height)
            #expect(abs(narrow - whole) / whole < 0.01, "\(less) pt narrower: \(narrow) vs \(whole)")
        }
    }
}

/// The CTO's ask after build 129: the hint labels as the screen draws them (window read-back, not
/// `ImageRenderer`), MENU and Next on Now Playing and Play on the main menu, for the before and
/// after pictures. The white copy must sit on the label.
@MainActor @Suite(.serialized, .windowTurn) struct HintCopyWindow {
    @Test func theHintLabelsOnScreen() async throws {
        let phone = PocketSnapshotTests.phones[2]
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        var s = sampleState(platform: .phone)
        s.service = .appleMusic
        if let first = s.library.first, let track = first.tracks.first {
            s.current = TrackRef(playlist: first.id, track: track.id)
        }
        s.isPlaying = true
        s.tourOn = true
        for (hint, name) in [(Hint.tourMenu, "menu"), (.tourNext, "next"), (.tourPlay, "play")] {
            s.hint = hint
            s.stack = hint == .tourPlay ? [Frame(screen: .main)] : [Frame(screen: .main), Frame(screen: .now)]
            // At the top of the breath about 1 s from now, when the picture is taken.
            s.hintAt = Date().timeIntervalSinceReferenceDate + 1.0 - FirstRunLight.period - FirstRunLight.breathIn
            let view = PocketSkin(state: s, interactive: false, phone: true)
                .environment(\.phoneSafeArea, phone.safe)
                .frame(width: phone.size.width, height: phone.size.height)
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: phone.size), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            window.contentView?.wantsLayer = true
            window.orderFrontRegardless()
            try await BrightnessFadeTests.wait(1.0)
            let image = try #require(CoverEdgeTests.windowImage(window), "\(name): no window picture")
            window.orderOut(nil)
            window.close()
            let scale = CGFloat(image.width) / phone.size.width
            // The wheel: MENU, Prev, Next and Play.
            let crop = CGRect(x: look.wheel.minX * scale, y: look.wheel.minY * scale,
                              width: look.wheel.width * scale, height: look.wheel.height * scale).integral
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let part = image.cropping(to: crop),
               let png = NSBitmapImageRep(cgImage: part).representation(using: .png, properties: [:]) {
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("hint-window-\(name)@\(Int(scale))x.png"))
            }
        }
    }
}
