import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Issue #1176 (P3): Allow comes while Hello still writes (the press at 101, Allow at 103, so
/// Hello's word is about half written). The frame after Allow must go on from the frame before
/// it: the word may not jump to the whole "hello".
@Suite @MainActor struct HelloJumpTests {
    let shots = FirstMusicSnapshotTests()
    static let frame = 1.0 / 120

    /// The same state as `FirstMusicSnapshotTests.allowed()` just before Allow: Hello on the screen.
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

    /// The screen's bytes (sRGB, rows from the top) at `scale`.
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

    /// Points (in pixels) whose red + green + blue changed by more than 120 from `a` to `b`, above
    /// the bottom 30 points (the flow's bottom line fades in there: not the word).
    func changed(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, scale: Int) throws -> Int {
        let x = try bytes(a), y = try bytes(b)
        #expect(x.w == y.w && x.h == y.h)
        let end = min(x.w * max(0, x.h - 30 * scale), y.data.count / 4) * 4
        var count = 0
        for i in stride(from: 0, to: end, by: 4) {
            let d = abs(Int(x.data[i]) - Int(y.data[i])) + abs(Int(x.data[i + 1]) - Int(y.data[i + 1]))
                + abs(Int(x.data[i + 2]) - Int(y.data[i + 2]))
            if d > 120 { count += 1 }
        }
        return count
    }

    @Test(arguments: [1, 3])
    func helloGoesOnWritingWhenAllowComesWhileItWrites(scale: Int) throws {
        let before = pressed(), after = shots.allowed()
        #expect(before.top.screen == .hello && after.top.screen == .yourMusic && after.firstRun.startAt == 103)
        // Hello is about half written at Allow: 1.25 s after its start (the opening is 1.75 s).
        let t = 103 - before.helloAt - FirstHello.opening
        #expect(FirstHello.written(at: t) > 0.2 && FirstHello.written(at: t) < 0.8)
        let f = Self.frame
        let a = try shots.render(before, at: 103 - 2 * f, scale: scale, "hello-jump/before-2@\(scale)x.png", screenOnly: true)
        let b = try shots.render(before, at: 103 - f, scale: scale, "hello-jump/before-1@\(scale)x.png", screenOnly: true)
        let c = try shots.render(after, at: 103 + f, scale: scale, "hello-jump/after-1@\(scale)x.png", screenOnly: true)
        // Two Hello frames in a row: the pen moves a little.
        let control = try changed(a, b, scale: scale)
        // The last Hello frame to the first flow frame: no more than that, with some room.
        let jump = try changed(b, c, scale: scale)
        let room = 40 * scale * scale
        #expect(jump <= 3 * control + room, "Allow at Hello's \(t) s: \(jump) points changed at the hand-over, \(control) between two Hello frames")
    }
}
