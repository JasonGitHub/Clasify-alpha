import AppKit
import ClasifyCore
import Foundation
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-196 (card DB.1 A, Jason 23:28 JST 12-03): the Body spin. A half turn as the color spin,
/// with smoothstep in time: the old body turns 0 to 90° and goes to `bodyMiddle` tall, then the
/// new body turns −90° to 0 from `bodyMiddle` tall to its own size. No crossfade at 90°.
@Suite @MainActor struct K3DBodySpinTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    static let start = Date(timeIntervalSinceReferenceDate: 1_000)

    /// The time at which the spin is at `degrees` of its half turn.
    static func time(_ degrees: Double, turn: Double) -> Date {
        var (lo, hi) = (0.0, 1.0)
        for _ in 0..<60 {
            let mid = (lo + hi) / 2
            if 180 * K3DRenderer.smooth(mid) < degrees { lo = mid } else { hi = mid }
        }
        return start.addingTimeInterval(K3DFlip.spinFade + turn * hi)
    }

    static func spin(_ from: K3DBody, _ to: K3DBody, turn: Double = K3DFlip.spinPick) -> K3DFlip {
        K3DFlip.bodySpin(turn: turn, from: from, to: to, fromColor: .silver, toColor: .silver, at: start, screen: { nil }, old: { nil })
    }

    /// Both bodies are `bodyMiddle` tall at 90° (sqrt(613 × 518) = 563.5), and their own size at the ends.
    @Test(arguments: [(K3DBody.classic, K3DBody.nano(.silver)), (.nano(.silver), .classic)])
    func theScaleMeetsAtTheMiddleHeight(_ bodies: (K3DBody, K3DBody)) {
        let (from, to) = bodies
        #expect(abs(K3DFlip.bodyMiddle - 563.50) < 0.01)
        #expect(abs(K3DFlip.bodyScale(angle: 0, from: from, to: to) - 1) < 1e-12)
        #expect(abs(K3DFlip.bodyScale(angle: 89.999_999, from: from, to: to) * from.height - K3DFlip.bodyMiddle) < 1e-4)
        #expect(abs(K3DFlip.bodyScale(angle: 90, from: from, to: to) * to.height - K3DFlip.bodyMiddle) < 1e-9)
        #expect(abs(K3DFlip.bodyScale(angle: 180, from: from, to: to) - 1) < 1e-12)
        let half = K3DFlip.bodyScale(angle: 45, from: from, to: to)
        #expect(abs(half - (1 + K3DFlip.bodyMiddle / from.height) / 2) < 1e-12, "linear in the angle")
    }

    /// The pose, the drawn body, the scale and the 2D device through the spin.
    @Test(arguments: [(K3DBody.classic, K3DBody.nano(.silver)), (.nano(.silver), .classic)])
    func theOldBodyTurnsTo90ThenTheNewOne(_ bodies: (K3DBody, K3DBody)) {
        let (from, to) = bodies
        let flip = Self.spin(from, to)
        #expect(flip.isBodySpinning(at: Self.start))
        #expect(flip.shape(at: Self.start, live: to) == from && flip.flatOpacity(at: Self.start) == 0, "the 2D device is the new body")
        for degrees in [0.0, 45, 89, 91, 135, 180] {
            let date = degrees == 180 ? Self.start.addingTimeInterval(K3DFlip.spinFade + K3DFlip.spinPick) : Self.time(degrees, turn: K3DFlip.spinPick)
            let pose = flip.pose(at: date), look = flip.look(at: date)
            let before = degrees < 90
            #expect(abs(pose.angle - (before ? degrees : degrees - 180)) < 1e-6, "\(degrees)°: \(pose.angle)")
            #expect(flip.shape(at: date, live: to) == (before ? from : to), "\(degrees)°")
            #expect(abs(look.scale - K3DFlip.bodyScale(angle: degrees, from: from, to: to)) < 1e-6 && look.opacity == 1, "\(degrees)°")
            if before { #expect(flip.flatOpacity(at: date) == 0, "\(degrees)°: no 2D device to 90°") }
        }
        let after = Self.start.addingTimeInterval(flip.length + 0.01)  // the turn, and the spin's fade at each end
        #expect(!flip.isBodySpinning(at: after) && flip.shape(at: after, live: to) == to && flip.look(at: after).scale == 1)
        #expect(flip.flatOpacity(at: after) == 1)
    }

    /// The colors are the drawn body's, so the classic's and the silver nano's pictures (same
    /// tint) never mix; the color spin keeps its quad and its own colors.
    @Test func eachSideHasItsBodysTintAndPicture() throws {
        let from = K3DBody.classic, to = K3DBody.nano(.blue)
        let old = try #require(CGContext(
            data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage())
        let new = try #require(old.copy())
        let flip = K3DFlip.bodySpin(
            turn: K3DFlip.spinSettings, from: from, to: .nano(.silver), fromColor: .black, toColor: .blue, at: Self.start,
            screen: { new }, old: { old })
        let early = Self.time(30, turn: K3DFlip.spinSettings), late = Self.time(150, turn: K3DFlip.spinSettings)
        let a = flip.colors(at: early, live: .blue, shape: to), b = flip.colors(at: late, live: .blue, shape: to)
        #expect(a.black && a.tint == from.colored(.black).tint && a.screenTint == a.tint && a.oldTint == a.tint)
        #expect(!b.black && b.tint == to.tint && b.screenTint == b.tint && b.oldTint == b.tint)
        #expect(flip.shownScreen(at: early) === old && flip.shownScreen(at: late) === new)
        let color = K3DFlip.spin(turn: K3DFlip.spinSettings, fromBlack: false, at: Self.start) { nil }
        #expect(!color.isBodySpinning(at: early) && color.shape(at: early, live: to) == to)
    }

    /// A pick before 90° changes the body that comes in.
    @Test func aPickBefore90ChangesTheIncomingBody() {
        var flip = Self.spin(.classic, .nano(.silver))
        let early = Self.time(40, turn: K3DFlip.spinPick), late = Self.time(120, turn: K3DFlip.spinPick)
        #expect(flip.beforeMiddle(at: early) && !flip.beforeMiddle(at: late))
        flip.bodyComes(.nano(.silver), color: .red, screen: nil)
        #expect(flip.shape(at: late, live: .classic) == .nano(.red) && flip.spinColor(at: late) == .red)
    }

    /// A pick after 90° waits for one more spin: the 2D device (the next body already) stays
    /// hidden to the end of this spin, then shows again at rest.
    @Test func theNextSpinKeepsThe2DDeviceHidden() {
        var flip = Self.spin(.classic, .nano(.silver))
        let end = Self.start.addingTimeInterval(K3DFlip.spinFade + K3DFlip.spinPick)
        #expect(flip.flatOpacity(at: end) == 1)
        flip.nextSpinComes = true
        #expect(flip.flatOpacity(at: end) == 0)
        #expect(flip.flatOpacity(at: Self.start.addingTimeInterval(flip.length + 0.01)) == 1)
    }

    /// A color spin holds its body to the end when the Body changed after its 90° (Codex on #561).
    @Test func aColorSpinHoldsItsBody() {
        var flip = K3DFlip.spin(turn: K3DFlip.spinSettings, fromBlack: false, at: Self.start) { nil }
        let late = Self.start.addingTimeInterval(K3DFlip.spinFade + 0.4)
        #expect(flip.shape(at: late, live: .nano(.silver)) == .nano(.silver))
        flip.holdBody(.classic, color: .black)
        #expect(flip.shape(at: late, live: .nano(.silver)) == .classic)
        #expect(flip.shape(at: Self.start.addingTimeInterval(flip.length + 0.01), live: .nano(.silver)) == .nano(.silver))
    }

    /// The shadow's trail leaves out the poses of the other body across the swap at 90°.
    @Test func theTrailKeepsToOneBody() {
        let flip = Self.spin(.classic, .nano(.silver))
        let middle = Self.time(90, turn: K3DFlip.spinPick)
        #expect(K3DShadow.trail(flip, at: middle.addingTimeInterval(0.001)).isEmpty)
        #expect(K3DShadow.trail(flip, at: Self.time(60, turn: K3DFlip.spinPick)).count == 2)
    }

    /// For MATCH: frames at 0, 45, 89, 91, 135 and 180°, Classic to Nano and Nano to Classic, on
    /// Pick Your myPod, at 2x on purple, composed as `K3DFlipView` shows them: the drawn body at
    /// its scale, its shadow, and the new body's 2D device at its fade. One fixed canvas, the
    /// device's center at its center. PNGs: `pocket-k3d-bodyspin-<from>-<to>-<degrees>.png`.
    @Test(.enabled(if: Self.hasMetal, "no Metal device"), arguments: [DeviceBody.classic, .nano])
    func theBodySpinFrames(_ from: DeviceBody) throws {
        let to: DeviceBody = from == .classic ? .nano : .classic
        func state(_ body: DeviceBody) -> AppState {
            var s = AppState.silver
            s.bodyOn = true; s.nanoColor = .silver
            s.stack = [Frame(screen: .pickBody)]
            s.top.sel = DeviceBody.allCases.firstIndex(of: body) ?? 0
            s.colorAt = 1
            return s
        }
        let (old, new) = (state(from), state(to))
        let (oldBody, newBody) = (K3DBody.shown(old), K3DBody.shown(new))
        #expect(oldBody != newBody)
        let oldShot = try #require(K3DSpike.snapshot(old, time: 4, wheel: WheelLook()))
        let newShot = try #require(K3DSpike.snapshot(new, time: 4, wheel: WheelLook()))
        let turn = K3DFlip.spinPick
        let flip = K3DFlip.bodySpin(
            turn: turn, from: oldBody, to: newBody, fromColor: .silver, toColor: .silver, at: Self.start,
            screen: { newShot }, old: { oldShot })
        let canvas = CGSize(width: 520, height: 740)
        for degrees in [0.0, 45, 89, 91, 135, 180] {
            let date = degrees == 180 ? Self.start.addingTimeInterval(K3DFlip.spinFade + turn) : Self.time(degrees, turn: turn)
            let pose = flip.pose(at: date), look = flip.look(at: date), drawn = flip.shape(at: date, live: newBody)
            let colors = flip.colors(at: date, live: .silver, shape: newBody), shown = flip.flatOpacity(at: date)
            let renderer = try #require(K3DRenderer.renderer(for: drawn))
            let bytes = try #require(renderer.image(
                K3DPose(angle: pose.angle, black: colors.black, tint: colors.tint, scale: look.scale),
                screen: flip.shownScreen(at: date), screenTint: colors.screenTint, size: canvas, scale: 2))
            let body = try #require(K3DFadeFramesTests.image(bytes, Int(canvas.width) * 2, Int(canvas.height) * 2))
            let view = ZStack {
                Color(hex: 0x9b5fd0)
                // CLA-299 step 2: the 3D body's shadow shows always; the 2D device has none.
                K3DShadow(angle: pose.angle, lift: 0, black: colors.black, shape: drawn).scaleEffect(look.scale)
                Image(decorative: body, scale: 2)
                PocketSkin(state: new, interactive: false).environment(\.animationTime, 4)
                    .environment(\.pocketDropShadow, false).compositingGroup().opacity(shown)
            }
            .frame(width: canvas.width, height: canvas.height)
            let image = ImageRenderer(content: view)
            image.scale = 2
            let png = try #require(image.cgImage.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) })
            #expect(png.count > 0)
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
                let name = "pocket-k3d-bodyspin-\(from.eventName)-\(to.eventName)-\(Int(degrees)).png"
                try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
            }
        }
    }

    /// For MATCH (Designer 2, CTO 12-04): the swap at 90°. Each body as the spin draws it at 80,
    /// 85 and 89° (the old body) and 91, 95 and 100° (the new one), alone, with no 2D device.
    /// The drawn heights at 89 and 91° are within 1 % of each other, so the body does not jump
    /// in height at the swap. PNGs: `pocket-k3d-swap-<from>-<to>-<degrees>.png`, on clear.
    @Test(.enabled(if: Self.hasMetal, "no Metal device"), arguments: [DeviceBody.classic, .nano])
    func theSwapKeepsTheHeight(_ from: DeviceBody) throws {
        let to: DeviceBody = from == .classic ? .nano : .classic
        let shape: (DeviceBody) -> K3DBody = { $0 == .classic ? .classic : .nano(.silver) }
        let flip = Self.spin(shape(from), shape(to))
        let canvas = CGSize(width: 520, height: 740), w = Int(canvas.width) * 2, h = Int(canvas.height) * 2
        var heights: [Double: Int] = [:]
        for degrees in [80.0, 85, 89, 91, 95, 100] {
            let date = Self.time(degrees, turn: K3DFlip.spinPick)
            let pose = flip.pose(at: date), look = flip.look(at: date), drawn = flip.shape(at: date, live: shape(to))
            let renderer = try #require(K3DRenderer.renderer(for: drawn))
            let bytes = try #require(renderer.image(K3DPose(angle: pose.angle, tint: drawn.tint, scale: look.scale), screen: nil, size: canvas, scale: 2))
            // The drawn body's height: the rows with any pixel that is not clear (BGRA, alpha last).
            let rows = (0..<h).filter { y in (0..<w).contains { x in bytes[(y * w + x) * 4 + 3] > 8 } }
            let height = (rows.last ?? 0) - (rows.first ?? 0) + 1
            heights[degrees] = height
            print("CLA-196 swap \(from.eventName) to \(to.eventName) at \(Int(degrees))°: \(drawn.front), height \(height) px at 2x")
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
               let image = K3DFadeFramesTests.image(bytes, w, h),
               let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("pocket-k3d-swap-\(from.eventName)-\(to.eventName)-\(Int(degrees)).png"))
            }
        }
        let a = Double(try #require(heights[89])), b = Double(try #require(heights[91]))
        #expect(abs(a - b) / max(a, b) < 0.01, "89°: \(a) px, 91°: \(b) px")
    }
}
