import ClasifyCore
import CoreGraphics
import Metal
import Testing

@testable import ClasifySkins

/// CLA-196 (CTO 12-03): the Body setting switches the 3D body live. The tint is a uniform, so one
/// nano renderer draws all 6 colors, and the picture is the one the constant tint drew.
@Suite @MainActor struct K3DBodySwitchTests {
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
        #expect(K3DBody.shown(s) == K3DTry.body && PocketSkin.size(s) == PocketSkin.size)
        s.bodyOn = true
        #expect(K3DBody.shown(s) == .nano(.pink) && PocketSkin.size(s) == CGSize(width: 388, height: 518))
        s.body = .classic
        #expect(K3DBody.shown(s) == K3DTry.body)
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
