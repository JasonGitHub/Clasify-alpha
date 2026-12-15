import ClasifyCore
import CoreGraphics
import Foundation
import Metal
import Testing

@testable import ClasifySkins

/// CLA-196 (Jason 12-04, recording): on Pick Your Color a Nano color spin showed the small device
/// on the screen in a wrong color before 90° (Silver to Pink: mint; Pink to Black: bright pink).
/// The 2D layer had the old picture, but the 3D light's change on the LCD was read from the new
/// picture. To 90° the frame must be the old color's frame, the small device too; from 90° the
/// new one's. Each frame is checked against the same pose drawn from that color's picture only:
/// the whole frame, and the small device's mean color by number.
@Suite(.timed) @MainActor struct K3DColorTurnTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }
    /// The spin's angles checked: two before 90° (with the 2D layer, and the 3D LCD alone) and two after.
    static let angles = [45.0, 80, 100, 135]
    /// The checks draw at 1x, so all 30 spins stay quick on CI; the saved PNGs are at 2x.
    static let scale = 1
    /// The spins of Jason's recording, saved as PNGs for the look check (`SNAPSHOT_DIR`).
    static let saved: [(DeviceColor, DeviceColor)] = [(.silver, .pink), (.pink, .blue), (.blue, .pink), (.pink, .black), (.black, .silver)]

    /// A state on `screen` in `color`: the nano with the Body setting, or the classic.
    static func state(_ screen: Screen, _ color: DeviceColor, nano: Bool) -> AppState {
        var s = AppState.silver
        s.stack = [Frame(screen: screen)]
        if nano { (s.bodyOn, s.body, s.nanoColor) = (true, .nano, color) } else { s.deviceColor = color }
        if screen == .color { s.top.sel = DeviceColor.allCases.firstIndex(of: color) ?? 1 }  // the color selected
        return s
    }

    /// The image drawn into a bitmap of its own, so its pixels cannot change later.
    static func copy(_ image: CGImage) throws -> CGImage {
        try probe(image, lcd: image, rect: .zero)
    }

    /// `base` with the LCD (`lcd`, points from the top left) taken from `other`, at 2x: only the
    /// screen's picture differs, so a frame drawn from it shows where the small device is.
    static func probe(_ base: CGImage, lcd other: CGImage, rect: CGRect) throws -> CGImage {
        let w = base.width, h = base.height
        let context = try #require(CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue))
        let all = CGRect(x: 0, y: 0, width: w, height: h)
        context.draw(base, in: all)
        // Core Graphics counts y from the bottom.
        context.clip(to: CGRect(x: rect.minX * 2, y: Double(h) - rect.maxY * 2, width: rect.width * 2, height: rect.height * 2))
        context.draw(other, in: all)
        return try #require(context.makeImage())
    }

    /// The largest difference of any channel between two frames. Plain loops over the bytes:
    /// the tests build without optimization.
    static func worst(_ a: [UInt8], _ b: [UInt8]) -> Int {
        a.withUnsafeBufferPointer { a in
            b.withUnsafeBufferPointer { b in
                var worst = 0
                for i in 0..<min(a.count, b.count) {
                    let d = Int(a[i]) - Int(b[i])
                    if d > worst { worst = d } else if -d > worst { worst = -d }
                }
                return worst
            }
        }
    }

    /// The pixels (byte offsets) where two frames differ by more than 6 in a channel.
    static func mask(_ a: [UInt8], _ b: [UInt8]) -> [Int] {
        a.withUnsafeBufferPointer { a in
            b.withUnsafeBufferPointer { b in
                var pixels: [Int] = []
                var i = 0
                while i + 3 < min(a.count, b.count) {
                    for c in 0..<3 where abs(Int(a[i + c]) - Int(b[i + c])) > 6 {
                        pixels.append(i)
                        break
                    }
                    i += 4
                }
                return pixels
            }
        }
    }

    /// The mean color (R, G, B) of a BGRA frame over `pixels`.
    static func mean(_ frame: [UInt8], _ pixels: [Int]) -> SIMD3<Double> {
        guard !pixels.isEmpty else { return .zero }
        var (r, g, b) = (0.0, 0.0, 0.0)
        for i in pixels { (r, g, b) = (r + Double(frame[i + 2]), g + Double(frame[i + 1]), b + Double(frame[i])) }
        return SIMD3(r, g, b) / Double(pixels.count)
    }

    /// A mean color as whole numbers, for a message.
    static func rgb(_ c: SIMD3<Double>) -> String { "(\(Int(c.x.rounded())), \(Int(c.y.rounded())), \(Int(c.z.rounded())))" }

    /// One spin from `from` to `to` on `screen`: each angle's frame is the frame of that color's
    /// picture alone (worst channel 2), and the small device's mean color is that frame's within
    /// 2. `small`: the screen shows the small device, so its pixels must be found.
    func check(_ screen: Screen, from: DeviceColor, to: DeviceColor, nano: Bool, small: Bool, reference: K3DRenderer) throws {
        let state = Self.state(screen, to, nano: nano)
        let shape = nano ? K3DBody.nano(K3DBody.NanoColor(to)) : .classic
        // As the app takes them: one state, the spin's color on the 2D device (`colorChanged`).
        // Copied into plain bitmaps at once: the references read them again later, and one CI run
        // (475b6b0, Silver to Red after 90°) drew a reference with the other color's small device.
        let raw = (new: try #require(K3DSpike.snapshot(state, time: 0, wheel: WheelLook(), color: to)),
                   old: try #require(K3DSpike.snapshot(state, time: 0, wheel: WheelLook(), color: from)))
        let newShot = try Self.copy(raw.new), oldShot = try Self.copy(raw.old)
        defer {
            // A clue for that run, not a check: whether the renderer's own images changed since.
            for (name, image, copy) in [("new", raw.new, newShot), ("old", raw.old, oldShot)]
            where K3DNanoMatchTests.bgra(image) != K3DNanoMatchTests.bgra(copy) {
                print("CLA-196 color turn: the \(name) snapshot of \(from) to \(to) changed after it was taken")
            }
        }
        let lcd = K3DTry.lcd(shape)
        let shots = (old: oldShot, new: newShot)
        let probes = (old: try Self.probe(oldShot, lcd: newShot, rect: lcd), new: try Self.probe(newShot, lcd: oldShot, rect: lcd))
        let start = Date(timeIntervalSinceReferenceDate: 1_000), turn = screen == .color ? K3DFlip.spinPick : K3DFlip.spinSettings
        let flip = K3DFlip.spin(turn: turn, from: from, to: to, shape: shape, at: start, screen: { newShot }, old: { oldShot })
        let renderer = try #require(K3DRenderer.renderer(for: shape))
        let canvas = CGSize(width: shape.width + 120, height: shape.height + 120)
        // The spin's frames first, then the references: each renderer changes its picture only
        // when it must.
        var frames: [(angle: Double, before: Bool, pose: K3DPose, bytes: [UInt8])] = []
        for target in Self.angles {
            let u = (0...2_000).map { Double($0) / 2_000 }.min { a, b in
                abs(180 * K3DFlip.quad(a) - target) < abs(180 * K3DFlip.quad(b) - target)
            } ?? 0
            let date = start.addingTimeInterval(K3DFlip.spinFade + turn * u)
            let angle = flip.pose(at: date).angle, colors = flip.colors(at: date, live: to, shape: shape)
            let before = target < 90, color = before ? from : to
            #expect(colors.black == (color == .black) && colors.tint == shape.colored(color).tint, "\(from) to \(to) at \(target)°")
            let pose = K3DPose(angle: angle, black: colors.black, tint: colors.tint)
            let bytes = try #require(renderer.image(
                pose, screen: newShot, old: oldShot, screenTint: colors.screenTint, oldTint: colors.oldTint, size: canvas, scale: Self.scale))
            frames.append((angle: target, before: before, pose: pose, bytes: bytes))
            if ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] != nil, Self.saved.contains(where: { $0 == (from, to) }), screen == .color, nano {
                let big = try #require(renderer.image(
                    pose, screen: newShot, old: oldShot, screenTint: colors.screenTint, oldTint: colors.oldTint, size: canvas, scale: 2))
                K3DNanoMatchTests().save(
                    big, Int(canvas.width) * 2, Int(canvas.height) * 2, "color-turn-\(from.rawValue)-\(to.rawValue)-\(Int(target))")
            }
        }
        for before in [true, false] {
            let shot = before ? shots.old : shots.new, probe = before ? probes.old : probes.new
            let these = frames.filter { $0.before == before }
            let own = try these.map { try #require(reference.image($0.pose, screen: shot, size: canvas, scale: Self.scale)) }
            let probed = try these.map { try #require(reference.image($0.pose, screen: probe, size: canvas, scale: Self.scale)) }
            for (k, frame) in these.enumerated() {
                let name = "\(nano ? "nano" : "classic") \(screen) \(from) to \(to) at \(Int(frame.angle))°"
                let worst = Self.worst(frame.bytes, own[k])
                #expect(worst <= 2, "\(name): worst \(worst)")
                if worst > 2 {  // the frames, to look at (`SNAPSHOT_DIR`), and the reference drawn again
                    let (w, h) = (Int(canvas.width) * Self.scale, Int(canvas.height) * Self.scale)
                    let tag = "color-turn-fail-\(from.rawValue)-\(to.rawValue)-\(Int(frame.angle))"
                    K3DNanoMatchTests().save(frame.bytes, w, h, tag + "-frame")
                    K3DNanoMatchTests().save(own[k], w, h, tag + "-own")
                    K3DNanoMatchTests().save(probed[k], w, h, tag + "-probed")
                    let again = try #require(reference.image(frame.pose, screen: shot, size: canvas, scale: Self.scale))
                    let fresh = try #require(K3DRenderer(body: reference.body)).image(frame.pose, screen: shot, size: canvas, scale: Self.scale)
                    print("CLA-196 color turn: \(name): reference again \(Self.worst(again, own[k])) from its first, \(Self.worst(again, frame.bytes)) from the frame; a new renderer \(fresh.map { Self.worst($0, frame.bytes) } ?? -1) from the frame")
                }
                guard small else { continue }
                // The small device: where the picture with the other color's LCD draws otherwise.
                let pixels = Self.mask(own[k], probed[k])
                #expect(pixels.count >= 20, "\(name): small device \(pixels.count) px")
                let got = Self.mean(frame.bytes, pixels), want = Self.mean(own[k], pixels)
                let off = max(abs(got.x - want.x), abs(got.y - want.y), abs(got.z - want.z))
                #expect(off <= 2, "\(name): small device \(Self.rgb(got)), its color's own \(Self.rgb(want))")
            }
        }
    }

    /// Every Nano color change on Pick Your Color: 30 spins.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func everyNanoColorTurnOnPickYourColorShowsTheOldColorTo90Degrees() throws {
        let reference = try #require(K3DRenderer(body: .nano(.silver)))
        let colors = DeviceColor.allCases
        for from in colors {
            for to in colors where to != from {
                try check(.color, from: from, to: to, nano: true, small: true, reference: reference)
            }
        }
    }

    /// The classic's small setup device on Pick Your Color, and the Settings Color row's spins.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theClassicAndSettingsSpinsShowTheOldColorTo90Degrees() throws {
        let classic = try #require(K3DRenderer(body: .classic)), nano = try #require(K3DRenderer(body: .nano(.silver)))
        try check(.color, from: .silver, to: .black, nano: false, small: true, reference: classic)
        try check(.color, from: .black, to: .silver, nano: false, small: true, reference: classic)
        try check(.settings, from: .silver, to: .black, nano: false, small: false, reference: classic)
        try check(.settings, from: .pink, to: .blue, nano: true, small: false, reference: nano)
        try check(.settings, from: .black, to: .red, nano: true, small: false, reference: nano)
    }
}
