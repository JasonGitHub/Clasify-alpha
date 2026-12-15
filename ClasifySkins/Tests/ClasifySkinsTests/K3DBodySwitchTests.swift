import ClasifyCore
import CoreGraphics
import Metal
import Testing

@testable import ClasifySkins

/// CLA-196 (CTO 12-03): the Body setting switches the 3D body live. The tint is a uniform, so one
/// nano renderer draws all 6 colors, and the picture is the one the constant tint drew.
@Suite(.timed) @MainActor struct K3DBodySwitchTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    /// The largest difference of any channel between two frames.
    func worst(_ a: [UInt8], _ b: [UInt8]) -> Int {
        zip(a, b).reduce(0) { max($0, abs(Int($1.0) - Int($1.1))) }
    }

    /// The tint as a uniform draws what the tint as a constant in the source drew: every nano
    /// color and the classic, at rest with the 2D picture, turned, and on the back.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theUniformTintDrawsTheConstantTintsPicture() throws {
        let bodies = [K3DBody.classic] + K3DBody.NanoColor.allCases.map { K3DBody.nano($0) }
        for body in bodies {
            let uniform = try #require(K3DRenderer(body: body)), literal = try #require(K3DRenderer(body: body, literalTint: true))
            let color = K3DBody.NanoColor.allCases.first { K3DBody.nano($0) == body }
            let shot = try #require(K3DNanoMatchTests.snapshot(color))
            let canvas = CGSize(width: body.width + 120, height: body.height + 120)
            for angle in [0.0, 30, 180] {
                let pose = K3DPose(angle: angle, black: color == .black)
                let a = try #require(uniform.image(pose, screen: shot, size: canvas, scale: 2))
                let b = try #require(literal.image(pose, screen: shot, size: canvas, scale: 2))
                #expect(a.count == b.count && worst(a, b) <= 1, "\(color.map { "\($0)" } ?? "classic") at \(angle)°")
            }
        }
    }

    /// The silver nano's renderer, with a color's tint in the pose, draws that color's nano.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func oneNanoRendererDrawsEveryColor() throws {
        let shared = try #require(K3DRenderer.renderer(for: .nano(.silver)))
        #expect(K3DRenderer.renderer(for: .nano(.red)) === shared && K3DRenderer.renderer(for: .classic) !== shared)
        for color in K3DBody.NanoColor.allCases {
            let body = K3DBody.nano(color), own = try #require(K3DRenderer(body: body))
            let shot = try #require(K3DNanoMatchTests.snapshot(color))
            let canvas = CGSize(width: body.width + 120, height: body.height + 120)
            for angle in [0.0, 30] {
                let pose = K3DPose(angle: angle, black: color == .black, tint: body.tint)
                let a = try #require(shared.image(pose, screen: shot, size: canvas, scale: 2))
                let b = try #require(own.image(K3DPose(angle: angle, black: color == .black), screen: shot, size: canvas, scale: 2))
                #expect(worst(a, b) <= 1, "\(color) at \(angle)°")
            }
        }
    }

    /// The body drawn and the device's size follow the state: the classic with the flag off.
    @Test func theBodyAndTheSizeFollowTheState() {
        var s = AppState.silver
        s.body = .nano; s.nanoColor = .pink
        #expect(K3DBody.shown(s) == .classic && PocketSkin.size(s) == PocketSkin.classicSize)
        s.bodyOn = true
        #expect(K3DBody.shown(s) == .nano(.pink) && PocketSkin.size(s) == CGSize(width: 388, height: 518))
        s.body = .classic
        #expect(K3DBody.shown(s) == .classic)
        #expect(K3DShadow.outlineHull(angle: 0, lift: 0, drop: 0, body: .nano(.pink)).allSatisfy { $0.x >= -0.01 && $0.x <= 388.01 })
    }

    /// The 2D layer's color test: only the Black nano is Black, not the dark red one.
    @Test func onlyTheBlackNanosPictureIsBlack() throws {
        for color in K3DBody.NanoColor.allCases {
            let shot = try #require(K3DNanoMatchTests.snapshot(color)), body = K3DBody.nano(color)
            let picture = try #require(K3DTextures.picture(shot, size: body.textureSize))
            #expect(K3DTextures.isBlack(picture, width: body.textureSize.x, everyChannel: true) == (color == .black), "\(color)")
        }
    }
}

/// CLA-196 (CTO 12-03): a color spin on the nano shows the old color, its tint and its picture,
/// to 90°, then the new color, as the classic's spin does. Pink to blue, Black to Red and
/// Silver to Black on the nano, and the classic's Silver to Black.
@Suite(.timed) @MainActor struct K3DNanoSpinTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    /// The 2D device in a color, at 2x: the classic, or the nano with the Body setting.
    func shot(_ color: DeviceColor, nano: Bool) throws -> CGImage {
        var s = AppState.silver
        s.stack = [Frame(screen: .main)]  // the same screen in both colors: only the body differs
        if nano { (s.bodyOn, s.body, s.nanoColor) = (true, .nano, color) } else { s.deviceColor = color }
        return try #require(K3DSpike.snapshot(s, time: 0, wheel: WheelLook()))
    }

    @Test(.enabled(if: Self.hasMetal, "no Metal device"), arguments: [
        (DeviceColor.pink, DeviceColor.blue, true), (.black, .red, true), (.silver, .black, true), (.silver, .black, false),
    ])
    func theSpinShowsTheOldColorTo90DegreesThenTheNew(_ spin: (DeviceColor, DeviceColor, Bool)) throws {
        let (from, to, nano) = spin
        let shape = nano ? K3DBody.nano(K3DBody.NanoColor(to)) : .classic
        let oldShot = try shot(from, nano: nano), newShot = try shot(to, nano: nano)
        let start = Date(timeIntervalSinceReferenceDate: 1_000), turn = K3DFlip.spinSettings
        let flip = K3DFlip.spin(turn: turn, from: from, to: to, shape: shape, at: start, screen: { newShot }, old: { oldShot })
        let renderer = try #require(K3DRenderer.renderer(for: shape))
        let canvas = CGSize(width: shape.width + 120, height: shape.height + 120)
        // The times at which the spin's half turn is at 0, 45, 89, 91 and 180 degrees.
        for target in [0.0, 45, 89, 91, 180] {
            let u = (0...10_000).map { Double($0) / 10_000 }.min { a, b in
                abs(180 * K3DFlip.quad(a) - target) < abs(180 * K3DFlip.quad(b) - target)
            } ?? 0
            let date = start.addingTimeInterval(K3DFlip.spinFade + turn * u)
            let angle = flip.pose(at: date).angle, colors = flip.colors(at: date, live: to, shape: shape)
            let before = target < 90, color = before ? from : to
            #expect(colors.black == (color == .black) && colors.tint == shape.colored(color).tint, "\(spin) at \(target)°")
            let pose = K3DPose(angle: angle, black: colors.black, tint: colors.tint)
            let frame = try #require(renderer.image(
                pose, screen: newShot, old: oldShot, screenTint: colors.screenTint, oldTint: colors.oldTint, size: canvas, scale: 2))
            // The same pose drawn with only that color's own picture: the frame shows it.
            let own = try #require(K3DRenderer(body: shape.colored(color)))
            let expected = try #require(own.image(
                K3DPose(angle: angle, black: color == .black), screen: before ? oldShot : newShot, size: canvas, scale: 2))
            let worst = zip(frame, expected).reduce(0) { max($0, abs(Int($1.0) - Int($1.1))) }
            #expect(worst <= 1, "\(spin) at \(target)°: \(worst)")
        }
    }
}
