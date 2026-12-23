import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Issue #1203 (P3): at Allow the silk does not move, but its colour steps in one frame: pale
/// (added light) in the last Hello frame, deeper in the first flow frame. The silk's colour may
/// change only slowly, so the hand-over may change it no more than two Hello frames do.
@Suite @MainActor struct SilkStepTests {
    let shots = FirstMusicSnapshotTests()
    static let frame = 1.0 / 120

    /// Hello (the device arrived at 100), the press at 101.
    func pressed() -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        let env = { (now: Double) in Dependencies(now: { now }, random: { _ in 0 }) }
        _ = reduce(&s, .libraryWords(.appleMusic), env(99))
        _ = reduce(&s, .launch, env(100))
        _ = reduce(&s, .restored(token: 1, ok: false), env(100))
        _ = reduce(&s, .select, env(101))
        return s
    }

    func allowed(at allow: Double) -> AppState {
        var s = pressed()
        let env = { (now: Double) in Dependencies(now: { now }, random: { _ in 0 }) }
        _ = reduce(&s, .authDone(token: s.top.token, ok: true), env(allow))
        return s
    }

    /// The screen's bytes (sRGB, rows from the top).
    func bytes(_ b: NSBitmapImageRep) throws -> (w: Int, h: Int, data: [UInt8]) {
        let image = try #require(b.cgImage)
        let (w, h) = (image.width, image.height)
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let c = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        #expect(drawn)
        return (w, h, data)
    }

    /// The upper ribbon at the screen's right edge, in points of the rendered screen (the Pro Max
    /// draws the 300-point screen 1.3 times larger: 391 x 371). The word stays out of it at both
    /// Allow times, also when it is whole and close up (the frames of run 51192589807; Codex P2
    /// on 9c9198b: the first area held only the background above the silk).
    static let silkArea = CGRect(x: 330, y: 40, width: 58, height: 135)

    /// The area's mean colour (r, g, b, 0-255). The ribbons move a little in each frame, but their
    /// mean colour stays; a change in how they are drawn moves it.
    func meanColour(_ b: NSBitmapImageRep, scale: Int) throws -> [Double] {
        let x = try bytes(b)
        let r = Self.silkArea.applying(CGAffineTransform(scaleX: CGFloat(scale), y: CGFloat(scale))).integral
        var sum = [0.0, 0.0, 0.0], n = 0.0
        for row in Int(r.minY)..<min(Int(r.maxY), x.h) {
            for col in Int(r.minX)..<min(Int(r.maxX), x.w) {
                let i = (row * x.w + col) * 4
                for k in 0..<3 { sum[k] += Double(x.data[i + k]) }
                n += 1
            }
        }
        return sum.map { n > 0 ? $0 / n : 0 }
    }

    /// The largest change of the mean colour, in levels, over r, g and b.
    func silkChange(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, scale: Int) throws -> Double {
        let x = try meanColour(a, scale: scale), y = try meanColour(b, scale: scale)
        return zip(x, y).map { abs($0 - $1) }.max() ?? 0
    }

    /// Allow at Hello's 1.25 s (while it writes) and 3.75 s (a normal Allow: the word written,
    /// the tip shown). Hello's last two frames, then the flow's first.
    @Test(arguments: [1.25, 3.75])
    func theSilkKeepsItsColourAtAllow(helloTime: Double) throws {
        let before = pressed()
        let allow = before.helloAt + FirstHello.opening + helloTime
        let after = allowed(at: allow)
        #expect(before.top.screen == .hello && after.top.screen == .yourMusic && after.firstRun.startAt == allow)
        let f = Self.frame, scale = 3, name = "silk-step/allow-\(helloTime)s"
        let a = try shots.render(before, at: allow - 2 * f, scale: scale, "\(name)/-2f@3x.png", screenOnly: true)
        let b = try shots.render(before, at: allow - f, scale: scale, "\(name)/-1f@3x.png", screenOnly: true)
        let c = try shots.render(after, at: allow + f, scale: scale, "\(name)/+1f@3x.png", screenOnly: true)
        _ = try shots.render(after, at: allow + 2 * f, scale: scale, "\(name)/+2f@3x.png", screenOnly: true)
        let control = try silkChange(a, b, scale: scale), step = try silkChange(b, c, scale: scale)
        #expect(step <= 3 * control + 0.15, "Allow at Hello's \(helloTime) s: the silk's mean colour changed \(step) levels at the hand-over, \(control) between two Hello frames")
    }

    /// The fix changes only the turn: from 6.4 s after Allow the silk is drawn as before (all in
    /// the flow's clear layer, at the flow's own strength), so those frames stay as they were.
    /// Before Allow Hello draws the screen, and the fix does not touch it.
    @Test(arguments: [0.0, 1.25, 3.75, 12])
    func fromTheLightScreenOnTheSilkIsDrawnAsBefore(helloTime: Double) {
        for t in stride(from: FirstMusic.read + 0.6, through: 12, by: 0.05) {
            #expect(FirstMusic.silkInLayer(at: t) == 1, "t \(t): part of the silk is still on the screen")
            #expect(FirstHello.silk(at: helloTime + t) == 1, "t \(t): Hello's fade in still dims the silk")
        }
        // While the screen is dark the silk is all on the screen, as Hello draws it.
        for t in stride(from: 0, through: 1.8, by: 0.05) { #expect(FirstMusic.silkInLayer(at: t) == 0) }
    }

    /// The silk along the line of the word "Music" (2x pixels, summed r + g + b), drawn on a black
    /// screen by `drawScreenSilk`, with the word's clear cut or without it.
    func silkOnTheWord(light: Double, cut: Bool) throws -> Double {
        let renderScale = 2.0
        let canvas = SwiftUI.Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            FirstMusic.drawScreenSilk(&context, clock: 2, opacity: 1, light: light, yScale: 1) { layer in
                if cut { FirstMusic.drawCut(layer, FirstMusic.shape.main, opacity: 1) }
            }
        }.frame(width: 300, height: 300)
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = renderScale
        let image = try #require(renderer.cgImage)
        let (w, h) = (image.width, image.height)
        var data = [UInt8](repeating: 0, count: w * h * 4)
        try data.withUnsafeMutableBytes { raw in
            let c = try #require(CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                           space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        let shape = FirstMusic.shape
        var sum = 0.0
        for (k, p) in shape.points.enumerated() where k % 4 == 0 && shape.along[k] < shape.mainLength {
            let x = Int(((p.x * FirstMusic.scale + FirstMusic.origin.x) * renderScale).rounded())
            let y = Int(((p.y * FirstMusic.scale + FirstMusic.origin.y) * renderScale).rounded())
            // 7 x 7 pixels (3.5 points) round the line: well inside the cut's full part (7.4 points wide).
            for yy in max(0, y - 3)...min(h - 1, y + 3) {
                for xx in max(0, x - 3)...min(w - 1, x + 3) {
                    let i = (yy * w + xx) * 4
                    sum += Double(data[i]) + Double(data[i + 1]) + Double(data[i + 2])
                }
            }
        }
        return sum
    }

    /// Codex P2 on a1f843b: the silk drawn on the dark screen must part around the word, as the
    /// silk in the flow's layer does (the clear cut, `drawCut`). On the word's line the cut takes
    /// out about 95 % of it. Red run App 51236412110 (screen silk without the cut): 1,362,730 with
    /// the cut against a limit of 272,546 at light 0, and 1,272,409 against 254,482 at light 0.5.
    @Test(arguments: [0.0, 0.5])
    func theScreenSilkPartsAroundTheWord(light: Double) throws {
        let open = try silkOnTheWord(light: light, cut: false), parted = try silkOnTheWord(light: light, cut: true)
        #expect(open > 500, "light \(light): no silk crosses the word (\(open)), so this test proves nothing")
        #expect(parted <= 0.2 * open, "light \(light): the silk on the word's line is \(parted) with the cut, \(open) without")
    }
}
