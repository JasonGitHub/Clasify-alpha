import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Flow glide 120 (CTO-approved plan 19-12, gate P1): on the iPhone the Cover Flow glide takes its
/// place from the app's own 120 Hz clock with the closed form `CoverFlowSpring`, not SwiftUI's
/// `CoverFlowStrip.glide` animation. It must draw the same curve: SwiftUI's own spring, sampled,
/// within 0.25 pt on the Pro Max (one cover = 28.6 units x 1.304 = 37.3 pt).
@Suite struct FlowGlideSpringTests {
    /// 0.25 pt on the Pro Max, in covers.
    static let tolerance = 0.25 / (28.6 * 1.304)
    /// SwiftUI's spring of the built glide (`spring(response: 0.3, dampingFraction: 1)`).
    static let swiftUI = Spring(response: CoverFlowSpring.response, dampingRatio: 1)

    /// SwiftUI's place at `t` seconds after a start at `from` with `speed` (covers a second) to `to`.
    static func swiftUIPos(from: Double, speed: Double, to: Double, t: Double) -> Double {
        from + swiftUI.value(target: to - from, initialVelocity: speed, time: t)
    }

    static func swiftUISpeed(from: Double, speed: Double, to: Double, t: Double) -> Double {
        swiftUI.velocity(target: to - from, initialVelocity: speed, time: t)
    }

    static let times = stride(from: 0.0, through: 1.2, by: 1.0 / 240).map { $0 }


    /// Fast steps: each new middle cover retargets the glide from its place and speed then.
}

/// Flow glide 120: the glide on the clock starts, retargets and stops as SwiftUI's
/// `.animation(glide)` on the middle cover and on `resting` did; the strip's place at the clock's
/// time; the move clock's hold.
@MainActor @Suite struct FlowGlideClockTests {
    let letters = CoverFlowSpinSnapshotTests()

    func key(sel: Int, resting: Bool = true, strip: Bool = false) -> FlowGlideClock.Key {
        var s = AppState()
        s.top.sel = sel
        return FlowGlideClock.Key(s, sel: sel, middle: "album \(sel)", resting: resting, strip: strip)
    }



    /// Codex on #1060: the body draws the new middle cover before the change runs, so a glide
    /// at rest starts on the old middle cover, not on a place drawn later or long ago.


    /// CLA-247: the same middle cover at a new place moves there at once; CLA-343: a new strip too.



    /// Root fix of the 60 Hz fault (build 140): a thumb touch between two ticks retargets the
    /// strip; its body run must draw the next frame's place, not the last tick's (the same place).

    /// The strip's hold keeps the clock ticking apart from the moves: `finish` ends moves only, and
    /// a hold never moves the time.
}

/// Flow glide 120: pictures for the design check. Each frame of a glide is drawn twice on the
/// Pro Max: where SwiftUI's spring puts the strip today (`CoverFlowStrip.glide`) and where the
/// clocked strip puts it (`PocketCoverFlow.clockedPlace` with `FlowGlideClock`), side by side with
/// their difference x8 (`phone-pro-max-flow120-<glide>-<frame>.png`, every 4th frame of 120 a
/// second, 1x), and `flow120-<glide>.txt`: frame, time, the two places in covers, the gap in
/// points, and the pixels that differ.
@MainActor @Suite struct FlowGlidePictureTests {
    let letters = CoverFlowSpinSnapshotTests()

    /// A 1-cover glide, and 3 fast steps 60 ms apart, from album 20.

    /// Today | clocked | their difference x8, and the count of pixels that differ by more than 8.
    static func sideBySide(_ a: CGImage, _ b: CGImage) throws -> (CGImage, Int) {
        let w = a.width, h = a.height
        let ra = NSBitmapImageRep(cgImage: a), rb = NSBitmapImageRep(cgImage: b)
        let out = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w * 3, pixelsHigh: h, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                bytesPerRow: 0, bitsPerPixel: 0))
        let ctx = try #require(NSGraphicsContext(bitmapImageRep: out))
        ctx.cgContext.draw(a, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.cgContext.draw(b, in: CGRect(x: w, y: 0, width: w, height: h))
        var count = 0
        var pa = [Int](repeating: 0, count: 4), pb = [Int](repeating: 0, count: 4), px = [0, 0, 0, 255]
        for y in 0..<h {
            for x in 0..<w {
                ra.getPixel(&pa, atX: x, y: y)
                rb.getPixel(&pb, atX: x, y: y)
                let d = (0..<3).map { abs(pa[$0] - pb[$0]) }.max() ?? 0
                if d > 8 { count += 1 }
                px[0] = min(255, d * 8)
                px[1] = px[0]
                px[2] = px[0]
                out.setPixel(&px, atX: 2 * w + x, y: y)
            }
        }
        return (try #require(out.cgImage), count)
    }
}

/// Flow glide 120: SwiftUI runs the body for a new state before its `onChange`: until the change
/// has run, the strip stays where it was, so no frame shows the new middle cover before the glide.
@MainActor @Suite struct FlowGlideHoldTests {
    func key(sel: Int, resting: Bool = true, strip: Bool = false) -> FlowGlideClock.Key {
        var s = AppState()
        s.top.sel = sel
        return FlowGlideClock.Key(s, sel: sel, middle: "album \(sel)", resting: resting, strip: strip)
    }

}
