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

    /// The silk's area at the screen's right edge, in points of the rendered screen (the Pro Max
    /// draws the 300-point screen 1.3 times larger: 391 x 371): both ribbons cross it, and the
    /// word (it ends near x 300 at rest) and the bottom tip stay out of it (Codex P2 on 9c9198b:
    /// the first area held only the background above the silk).
    static let silkArea = CGRect(x: 312, y: 40, width: 76, height: 290)

    /// The summed colour change (r + g + b) over the silk area from `a` to `b`, in levels per point.
    func silkChange(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, scale: Int) throws -> Double {
        let x = try bytes(a), y = try bytes(b)
        #expect(x.w == y.w && x.h == y.h)
        let r = Self.silkArea.applying(CGAffineTransform(scaleX: CGFloat(scale), y: CGFloat(scale))).integral
        var sum = 0, n = 0
        for row in Int(r.minY)..<min(Int(r.maxY), x.h) {
            for col in Int(r.minX)..<min(Int(r.maxX), x.w) {
                let i = (row * x.w + col) * 4
                sum += abs(Int(x.data[i]) - Int(y.data[i])) + abs(Int(x.data[i + 1]) - Int(y.data[i + 1]))
                    + abs(Int(x.data[i + 2]) - Int(y.data[i + 2]))
                n += 1
            }
        }
        return n > 0 ? Double(sum) / Double(n) : 0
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
        #expect(step <= 2 * control + 0.5, "Allow at Hello's \(helloTime) s: the silk changed \(step) levels a point at the hand-over, \(control) between two Hello frames")
    }
}
