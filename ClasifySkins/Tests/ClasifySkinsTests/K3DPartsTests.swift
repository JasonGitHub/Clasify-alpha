import AppKit
import ClasifyCore
import Foundation
import Metal
import Testing

@testable import ClasifySkins

/// CLA-105: Take apart's parts in the mesh, checked against the mock's own geometry code
/// (`k3d_src3.js` from design-review/beta-page/v3/k3d8, lines 11 to 226; CLA-129: about/k3d11/tools,
/// all of the `D11` path; CLA-150: about/k3d12-frozen, the `D12` path) run in Node. The mesh
/// puts the parts after the closed device, so the order differs from the mock's; the counts and
/// the sums of the positions do not.
@Suite(.timed) struct K3DPartsTests {
    let mesh = K3DMesh()

    func value(_ i: Int, _ k: Int) -> Double { Double(mesh.vertices[i * K3DMesh.stride + k]) }

    @Test func theCountsMatchTheMock() {
        #expect(mesh.vertexCount == 45798)
        #expect(mesh.indices.count == 167916)
        #expect(mesh.indices.count % 3 == 0)
    }

    /// Each part: its vertex count and the sums of its x, y and z (Node, to 3 places).
    @Test func eachPartMatchesTheMock() {
        let want: [Int: (n: Int, x: Double, y: Double, z: Double)] = [
            0: (7539, 69830.000, 394882.000, -63063.427),
            1: (8446, -0.000, 62303.000, 247089.541),
            2: (1766, -0.000, 284767.500, 57925.100),
            3: (1576, -82716.000, -195696.000, 47231.580),
            4: (1664, -520.000, 264071.000, 41878.820),
            5: (770, -0.000, -97790.000, 23139.150),
            6: (1766, -478.000, -51364.180, 38125.380),
            7: (7846, -3942.632, -537288.341, 58592.800),
            8: (818, 5036.000, -22050.000, 14887.600),
            9: (13607, -228004.000, -2167861.600, 255451.110),
        ]
        var got: [Int: (n: Int, x: Double, y: Double, z: Double)] = [:]
        for i in 0..<mesh.vertexCount {
            let part = Int(value(i, 12))
            let old = got[part] ?? (0, 0, 0, 0)
            got[part] = (old.n + 1, old.x + value(i, 0), old.y + value(i, 1), old.z + value(i, 2))
        }
        #expect(Set(got.keys) == Set(want.keys))
        for (part, w) in want {
            guard let g = got[part] else { continue }
            #expect(g.n == w.n, "part \(part): \(g.n) vertices")
            // Float positions: each sum may drift a little from the mock's doubles.
            #expect(abs(g.x - w.x) < 2 && abs(g.y - w.y) < 2 && abs(g.z - w.z) < 2, "part \(part): \(g)")
        }
    }

    /// Each material's vertex count, as in the mock.
    @Test func eachMaterialMatchesTheMock() {
        let want: [Int: Int] = [
            0: 844, 1: 1600, 2: 400, 3: 4973, 4: 101, 10: 831, 12: 5083, 13: 298, 14: 1221, 15: 7192, 16: 406, 17: 508,
            19: 20, 20: 192, 21: 3901, 22: 588, 23: 295, 24: 349, 25: 129, 27: 207, 28: 448, 29: 256, 30: 1650, 32: 650,
            34: 3261, 35: 418, 36: 3076, 37: 4444, 38: 545, 39: 73, 40: 149, 41: 32, 42: 24, 43: 296, 44: 802, 45: 536,
        ]
        var got: [Int: Int] = [:]
        for i in 0..<mesh.vertexCount { got[Int(value(i, 11)), default: 0] += 1 }
        #expect(got == want)
    }

    /// #264 design check: the screen module's face (part 4, material 3) reads the picture at the
    /// closed front's uv (the mock's `uvOf`, and `pu = vuv`), so its LCD picture is the closed
    /// device's size. The picture's rect (the front texture's pixels 66 to 666 and 65 to 515)
    /// lies inside the module's face, so no picture pixel falls outside the module.
    @Test func theModuleShowsThePictureAtTheClosedSize() {
        var worst = 0.0, n = 0
        var lo = (x: Double.infinity, y: Double.infinity), hi = (x: -Double.infinity, y: -Double.infinity)
        for i in 0..<mesh.vertexCount where value(i, 12) == 4 && value(i, 11) == 3 {
            let x = value(i, 0), y = value(i, 1)
            let du = abs(value(i, 6) - (x / 366 + 0.5)), dv = abs(value(i, 7) - (0.5 - y / 613))
            worst = max(worst, du, dv)
            lo = (min(lo.x, x), min(lo.y, y))
            hi = (max(hi.x, x), max(hi.y, y))
            n += 1
        }
        #expect(n > 0)
        #expect(worst < 1e-4, "uv off by \(worst)")
        let picture = (x0: 66.0 / 2 - 183, x1: 666.0 / 2 - 183, y0: 306.5 - 515.0 / 2, y1: 306.5 - 65.0 / 2)
        #expect(lo.x <= picture.x0 && hi.x >= picture.x1, "module x \(lo.x)...\(hi.x), picture \(picture.x0)...\(picture.x1)")
        #expect(lo.y <= picture.y0 && hi.y >= picture.y1, "module y \(lo.y)...\(hi.y), picture \(picture.y0)...\(picture.y1)")
    }

    /// Nothing new draws on the closed device: everything after it is a Take apart material (above
    /// 10.5), or the screen module, which the opaque window hides.
    @Test func thePartsComeAfterTheClosedDevice() {
        #expect(mesh.closedVertexCount < mesh.vertexCount && mesh.closedIndexCount < mesh.indices.count)
        for i in mesh.closedVertexCount..<mesh.vertexCount {
            let material = value(i, 11), part = value(i, 12)
            if !(material > 10.5 || part == 4) {
                Issue.record("vertex \(i): material \(material), part \(part)")
                break
            }
        }
        #expect(mesh.indices[..<mesh.closedIndexCount].allSatisfy { Int($0) < mesh.closedVertexCount })
    }
}

/// CLA-105 PR B: the renderer draws the parts apart, and the closed device as before.
@Suite(.timed) @MainActor struct K3DApartRenderTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }
    /// The device's size with 100 points round it, so a part that comes toward the eye is not
    /// cut off at the frame's edge.
    static let pad = 100
    var size: CGSize { CGSize(width: PocketSkin.size.width + 2 * Double(Self.pad), height: PocketSkin.size.height + 2 * Double(Self.pad)) }

    /// The mock's vertex shader (K.3D.11): each part's move along z at `ex` 1, then all back 152 pt.
    @Test func thePartsMoveAsInTheMock() {
        #expect(K3DShader.apart == [-40, 240, 285, 277, 196, 313, 130, 62, 62, 140.5])
        #expect(K3DShader.apartBack == 152)
        #expect(K3DShader.source.contains("constant float apart[10] = { -40.0, 240.0, 285.0, 277.0, 196.0, 313.0, 130.0, 62.0, 62.0, 140.5 };"))
        #expect(K3DShader.source.contains("pp.z -= u.ex * 152.0;"))
        #expect(K3DShader.source.contains("if (pt > 6.5 && pt < 7.5) { pp.x = -pp.x; pp.z = 2.0 - pp.z; nn.x = -nn.x; nn.z = -nn.z; }"))
        #expect(K3DShader.source.contains("in.vo.z < 31.8"))  // the wheel hole's collar, T/2 − 2.2
    }

    /// K.3D.11: the drive is turned 180° about y; nothing else is.
    @Test func onlyTheDriveIsTurned() {
        let p = SIMD3<Float>(10, 20, 5)
        #expect(K3DShader.turnsDrive(p, part: 7) == SIMD3(-10, 20, -3))
        for part in [0, 6, 8, 9] { #expect(K3DShader.turnsDrive(p, part: Float(part)) == p) }
    }

    /// The mock's `draw`: closed, one pass of the closed device with back faces culled.
    @Test func closedDrawsOnePassCulled() {
        #expect(K3DRenderer.passes(ex: 0) == (all: false, cull: true, glass: false, shadow: false))
        #expect(K3DRenderer.passes(ex: 0.0004) == (all: true, cull: true, glass: false, shadow: false))
        #expect(K3DRenderer.passes(ex: 0.0008) == (all: true, cull: true, glass: true, shadow: true))
        #expect(K3DRenderer.passes(ex: 0.5) == (all: true, cull: false, glass: true, shadow: true))
    }

    func frame(_ pose: K3DPose, _ name: String) throws -> [UInt8] {
        let renderer = try #require(K3DRenderer.shared)
        if pose.ex > 0 { renderer.makePrintsNow() }  // the design frames show the prints
        let bytes = try #require(renderer.image(pose, screen: nil, size: size, scale: 2))
        save(bytes, name)
        return bytes
    }

    /// Opaque pixels at 2x in one row, `row` in device points from the device's top.
    func width(_ bytes: [UInt8], row: Int) -> Int {
        let w = Int(size.width) * 2, y = (row + Self.pad) * 2
        return (0..<w).filter { bytes[(y * w + $0) * 4 + 3] == 255 }.count
    }

    /// The parts' own geometry is hidden at the start of the move: a frame a hair apart draws
    /// every part, and looks as the closed device.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theStartLooksClosed() throws {
        let closed = try frame(K3DPose(), "k3d-apart-0")
        let hair = try frame(K3DPose(ex: 1e-9), "k3d-apart-hair")
        let worst = zip(closed, hair).map { abs(Int($0) - Int($1)) }.max() ?? 0
        #expect(worst <= 1, "largest difference \(worst)")
    }

    /// CLA-129: the closed device does not change with the K.3D.11 parts. From 12 back, side and
    /// edge views, a closed frame equals a frame a hair apart, which draws every part's index:
    /// no inside part shows through the shell. The PNGs are for the design check.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func noPartShowsThroughTheClosedShell() throws {
        let views: [(Double, Double)] = [(180, 0), (150, 0), (210, 0), (180, 20), (180, -20), (90, 0), (270, 0), (110, 15), (250, -15), (135, 30), (225, -30), (30, 10)]
        for (angle, tilt) in views {
            let name = "k3d-closed-\(Int(angle))-\(Int(tilt))"
            let closed = try frame(K3DPose(angle: angle, tilt: tilt), name)
            let hair = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1e-9), name + "-hair")
            let worst = zip(closed, hair).map { abs(Int($0) - Int($1)) }.max() ?? 0
            #expect(worst <= 1, "\(name): largest difference \(worst)")
        }
    }

    /// CLA-129 PR 2: the drive's K.3D.11 colors are in the shader: the lid's pressed band, the
    /// turquoise foam, and the label moved with the pad's cut-out. The PNGs show both of the
    /// drive's sides apart, for the design check against the mock.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theDriveHasItsK3D11Colors() throws {
        for line in ["float hook11(float2 o)", "c = float3(0.60, 0.86, 0.96)", "l -= float2(-49.0, -49.0);", "mm = 0.66;"] {
            #expect(K3DShader.source.contains(line), "\(line)")
        }
        for (angle, tilt) in [(125.0, 15.0), (150.0, 25.0), (210.0, -25.0), (330.0, 25.0), (30.0, -25.0)] {
            let bytes = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d-apart-drive-\(Int(angle))-\(Int(tilt))")
            #expect(width(bytes, row: 300) > 100)
        }
    }

    /// CLA-129 PR 3: the K.3D.11 shell parts. The PNGs show the open shell from front and side views, so
    /// the battery, the rails, the jack corner and the hold switch can be checked with the mock.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theShellHasItsK3D11Parts() throws {
        for (angle, tilt) in [(300.0, 25.0), (60.0, 25.0), (320.0, -30.0)] {
            let bytes = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d-apart-shell-\(Int(angle))-\(Int(tilt))")
            #expect(width(bytes, row: 300) > 100)
        }
    }

    /// CLA-129 PR 4: the K.3D.11 shell colors are in the shader: the battery film, the mirror
    /// floor, the thinner ribbons with the battery cable, the black tape and the jack corner. The
    /// PNGs show the shell's inside from the front, near the jack corner and the battery, and
    /// straight on (0°, tilt 20°) for the hold bracket's gold disc.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theShellHasItsK3D11Colors() throws {
        for line in ["float3 film(float2 o)", "float hw = 7.5", "float2 tq2 = o - float2(98.0, 160.0);", "float jst = jq.g"] {
            #expect(K3DShader.source.contains(line), "\(line)")
        }
        for (angle, tilt) in [(345.0, 35.0), (15.0, 35.0), (0.0, 20.0)] {
            let bytes = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d-apart-shell-colors-\(Int(angle))-\(Int(tilt))")
            #expect(width(bytes, row: 300) > 100)
        }
    }

    /// CLA-129 PR 5: the board's back with its K.3D.11 ports J3, J6 and J2, and the shield with no
    /// tape. The PNGs look at the board's back and the shield from behind, apart.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theBoardHasItsK3D11Ports() throws {
        for (angle, tilt) in [(160.0, 30.0), (200.0, -30.0)] {
            let bytes = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d-apart-board-\(Int(angle))-\(Int(tilt))")
            #expect(width(bytes, row: 300) > 100)
        }
    }

    /// CLA-129 PR 6: the screen cable as on Jason's screen photo. The PNGs look at the screen
    /// module's back, apart, where the cable bends down to the board.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theScreenCableHasItsK3D11Look() throws {
        #expect(K3DShader.source.contains("float ft = o.x < 42.5 ? 36.0 : 31.5;"))
        for (angle, tilt) in [(180.0, 35.0), (150.0, 15.0)] {
            let bytes = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d-apart-cable-\(Int(angle))-\(Int(tilt))")
            #expect(width(bytes, row: 300) > 100)
        }
    }

    /// CLA-150 PR 1 (K.3D.12 items 1 and 3): colour C, with the battery film in the photo's blue,
    /// the battery print at 65% with its small lines and marks, and the drive label at 62%. The
    /// PNGs are the frozen mock's reference poses (`ref_0..2.png`: 300° and 200° at tilt 25, and
    /// 0°), and close views of the battery and the drive label, for the design check.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theK3D12ColoursAndPrints() throws {
        for line in ["c *= float3(0.68, 1.32, 0.90);", "float2 l2 = l / 0.65;", "l = (l - float2(55.0, 24.0)) / 0.62 + float2(55.0, 24.0);"] {
            #expect(K3DShader.source.contains(line), "\(line)")
        }
        for (i, (angle, tilt)) in [(300.0, 25.0), (200.0, 25.0), (0.0, 0.0)].enumerated() {
            let bytes = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d12-ref-\(i)")
            #expect(width(bytes, row: 300) > 100)
        }
        for (angle, tilt) in [(345.0, 35.0), (150.0, 25.0)] {
            _ = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d12-print-\(Int(angle))-\(Int(tilt))")
        }
    }

    /// CLA-150 PR 2 (K.3D.12 item 2): round corners on the foam pad (with its fillets), the
    /// thinner drive bumpers, the steel jack can and the black tape. The PNGs are the frozen
    /// reference poses and close views of the pad, the bumpers and the jack corner.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theK3D12CornersAreRound() throws {
        #expect(K3DShader.source.contains("float2 tq3 = abs(tq2) - float2(33.0, 27.0);"))
        for (i, (angle, tilt)) in [(300.0, 25.0), (200.0, 25.0), (0.0, 0.0)].enumerated() {
            let bytes = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d12-corners-ref-\(i)")
            #expect(width(bytes, row: 300) > 100)
        }
        for (angle, tilt) in [(330.0, 25.0), (60.0, 25.0), (15.0, 35.0)] {
            _ = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d12-corners-\(Int(angle))-\(Int(tilt))")
        }
    }

    /// CLA-150 PR 3 (K.3D.12 item 4): the blue foam is pale sky blue with smooth grain, round
    /// sparkle dots and matte, lighter cut sides. The PNGs are the frozen reference poses and close
    /// views of the pad and the U on the drive lid.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theK3D12FoamIsPaleSkyBlue() throws {
        for line in ["float vn12(float2 p)", "float sp12(float2 p, float cs, float rr, float pr)", "c = float3(0.60, 0.86, 0.96)"] {
            #expect(K3DShader.source.contains(line), "\(line)")
        }
        for (i, (angle, tilt)) in [(300.0, 25.0), (200.0, 25.0), (0.0, 0.0)].enumerated() {
            let bytes = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d12-foam-ref-\(i)")
            #expect(width(bytes, row: 300) > 100)
        }
        for (angle, tilt) in [(330.0, 25.0), (150.0, 25.0)] {
            _ = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d12-foam-\(Int(angle))-\(Int(tilt))")
        }
    }

    /// CLA-150 PR 4 (K.3D.12 item 5): the real shadow. One lamp's map, drawn only apart, darkens
    /// the lamp's light on the inside parts; their painted shadows are off then. The closed device
    /// has no map and does not change. The PNGs are the frozen reference poses and close views,
    /// and the same poses with the real shadow off (K.3D.11's painted shadows), for the design check.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theK3D12ShadowIsReal() throws {
        for line in ["if (real > 0.5) sh = 1.0;", "E = Ea + (E - Ea) * vis;", "sh = pow(sh, 1.35);"] {
            #expect(K3DShader.source.contains(line), "\(line)")
        }
        #expect(MemoryLayout<K3DRenderer.Uniforms>.stride == 256)  // CLA-196: + the body's tint (float4)
        let renderer = try #require(K3DRenderer())
        renderer.makePrintsNow()
        let closed = try #require(renderer.image(K3DPose(angle: 200, tilt: 25), screen: nil, size: size, scale: 2))
        #expect(!renderer.hasShadowMap)
        renderer.realShadows = false
        let closedOff = try #require(renderer.image(K3DPose(angle: 200, tilt: 25), screen: nil, size: size, scale: 2))
        #expect(closed == closedOff)
        let poses: [(Double, Double)] = [(300, 25), (200, 25), (0, 0), (330, 25), (150, 25), (60, 25)]
        var off: [[UInt8]] = []
        for (angle, tilt) in poses {
            renderer.makePrintsNow()
            let bytes = try #require(renderer.image(K3DPose(angle: angle, tilt: tilt, ex: 1), screen: nil, size: size, scale: 2))
            save(bytes, "k3d12-shadow-\(Int(angle))-\(Int(tilt))-off")
            off.append(bytes)
        }
        renderer.realShadows = true
        for (i, (angle, tilt)) in poses.enumerated() {
            renderer.makePrintsNow()
            let bytes = try #require(renderer.image(K3DPose(angle: angle, tilt: tilt, ex: 1), screen: nil, size: size, scale: 2))
            #expect(renderer.hasShadowMap)
            save(bytes, i < 3 ? "k3d12-shadow-ref-\(i)" : "k3d12-shadow-\(Int(angle))-\(Int(tilt))")
            #expect(width(bytes, row: 300) > 100)
            let changed = zip(bytes, off[i]).filter { abs(Int($0) - Int($1)) > 8 }.count
            if i != 2 { #expect(changed > 2000, "\(angle), \(tilt): \(changed) bytes changed") }
        }
        // The CTO's ask (20:11 JST 11-19): the face of the U foam on the drive lid, seen from
        // behind and to the side, between the open shell and the drive.
        for (angle, tilt) in [(115.0, 30.0), (125.0, -25.0), (100.0, 15.0), (235.0, 30.0)] {
            renderer.makePrintsNow()
            let bytes = try #require(renderer.image(K3DPose(angle: angle, tilt: tilt, ex: 1), screen: nil, size: size, scale: 2))
            save(bytes, "k3d12-shadow-lid-\(Int(angle))-\(Int(tilt))")
        }
        _ = try #require(renderer.image(K3DPose(), screen: nil, size: size, scale: 2))
        #expect(!renderer.hasShadowMap, "closing frees the map")
    }

    /// CLA-155 (K.3D.13): the prints and the back's etch say Cappy; lines with the copyright sign
    /// keep CappyAI. The PNGs are the frozen K.3D.13 reference poses: the back, and three apart.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theK3D13PrintsSayCappy() throws {
        let back = try frame(K3DPose(angle: 180), "k3d13-back-180-0")
        #expect(width(back, row: 300) > 300)
        for (i, (angle, tilt)) in [(300.0, 25.0), (200.0, 25.0), (345.0, 35.0)].enumerated() {
            let bytes = try frame(K3DPose(angle: angle, tilt: tilt, ex: 1), "k3d13-apart-ref-\(i)")
            #expect(width(bytes, row: 300) > 100)
        }
    }

    /// Apart, the plate comes 68 pt toward the eye, so the device is wider on screen. The PNGs
    /// show the open pose of PR C (305°, tilt 20°) for the design check.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func apartThePlateComesForward() throws {
        let closed = try frame(K3DPose(), "k3d-closed-front")
        let apart = try frame(K3DPose(ex: 1), "k3d-apart-front")
        #expect(width(apart, row: 450) > width(closed, row: 450) + 8, "\(width(apart, row: 450)) vs \(width(closed, row: 450))")
        for (ex, name) in [(0.5, "half"), (1.0, "full")] {
            for black in [false, true] {
                let bytes = try frame(K3DPose(angle: 305, tilt: 20, ex: ex, black: black), "k3d-apart-305-\(name)-\(black ? "black" : "silver")")
                #expect(width(bytes, row: 300) > 100)
            }
        }
        _ = try frame(K3DPose(angle: 180, ex: 1), "k3d-apart-back")
    }

    /// The open pose with the About screen, as the mock's frames show it, for a 1:1 design check:
    /// `pocket-k3d-apart-305-{half,full}-{silver,black}-about.png`.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func apartWithTheAboutScreen() throws {
        let renderer = try #require(K3DRenderer.shared)
        for black in [false, true] {
            var state = AppState.silver
            state.deviceColor = black ? .black : .silver
            state.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .about)]
            let shot = try #require(K3DSpike.snapshot(state))
            for (ex, name) in [(0.5, "half"), (1.0, "full")] {
                let pose = K3DPose(angle: 305, tilt: 20, ex: ex, black: black)
                renderer.makePrintsNow()
                let bytes = try #require(renderer.image(pose, screen: shot, size: size, scale: 2))
                save(bytes, "k3d-apart-305-\(name)-\(black ? "black" : "silver")-about")
                #expect(width(bytes, row: 300) > 100)
            }
        }
    }

    func save(_ bytes: [UInt8], _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let w = Int(size.width) * 2, h = Int(size.height) * 2
        var copy = bytes
        let image = copy.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage()
        }
        guard let image, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("pocket-\(name).png"))
    }

    /// CLA-105 B3: the first apart frame does not wait for the prints. They are drawn off the
    /// main actor, bound when ready, and released when the device is closed again. Its own
    /// renderer, so other tests' frames do not close it in between.
    @Test(.enabled(if: Self.hasMetal, "no Metal device")) func theFirstApartFrameDoesNotWaitForThePrints() async throws {
        let renderer = try #require(K3DRenderer())
        let clock = ContinuousClock()
        let start = clock.now
        _ = try #require(renderer.image(K3DPose(angle: 305, tilt: 20, ex: 0.1), screen: nil, size: size, scale: 2))
        let first = clock.now - start
        #expect(!renderer.printsReady, "the first frame does not draw the prints itself")
        await renderer.preparePrints().value
        let ready = clock.now - start
        #expect(renderer.printsReady)
        _ = try #require(renderer.image(K3DPose(angle: 305, tilt: 20, ex: 0.2), screen: nil, size: size, scale: 2))
        #expect(renderer.printsReady)
        _ = try #require(renderer.image(K3DPose(), screen: nil, size: size, scale: 2))
        #expect(!renderer.printsReady, "closed again: the prints are released")
        print("CLA-105 B3: first apart frame \(first), prints ready after \(ready)")
    }
}
