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
struct K3DPartsTests {
    let mesh = K3DMesh()

    func value(_ i: Int, _ k: Int) -> Double { Double(mesh.vertices[i * K3DMesh.stride + k]) }


    /// Each part: its vertex count and the sums of its x, y and z (Node, to 3 places).

    /// Each material's vertex count, as in the mock.

    /// #264 design check: the screen module's face (part 4, material 3) reads the picture at the
    /// closed front's uv (the mock's `uvOf`, and `pu = vuv`), so its LCD picture is the closed
    /// device's size. The picture's rect (the front texture's pixels 66 to 666 and 65 to 515)
    /// lies inside the module's face, so no picture pixel falls outside the module.

    /// Nothing new draws on the closed device: everything after it is a Take apart material (above
    /// 10.5), or the screen module, which the opaque window hides.
}

/// CLA-105 PR B: the renderer draws the parts apart, and the closed device as before.
@Suite @MainActor struct K3DApartRenderTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }
    /// The device's size with 100 points round it, so a part that comes toward the eye is not
    /// cut off at the frame's edge.
    static let pad = 100
    var size: CGSize { CGSize(width: PocketSkin.size.width + 2 * Double(Self.pad), height: PocketSkin.size.height + 2 * Double(Self.pad)) }

    /// The mock's vertex shader (K.3D.11): each part's move along z at `ex` 1, then all back 152 pt.

    /// K.3D.11: the drive is turned 180° about y; nothing else is.

    /// The mock's `draw`: closed, one pass of the closed device with back faces culled.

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

    /// CLA-129: the closed device does not change with the K.3D.11 parts. From 12 back, side and
    /// edge views, a closed frame equals a frame a hair apart, which draws every part's index:
    /// no inside part shows through the shell. The PNGs are for the design check.

    /// CLA-129 PR 2: the drive's K.3D.11 colors are in the shader: the lid's pressed band, the
    /// turquoise foam, and the label moved with the pad's cut-out. The PNGs show both of the
    /// drive's sides apart, for the design check against the mock.

    /// CLA-129 PR 3: the K.3D.11 shell parts. The PNGs show the open shell from front and side views, so
    /// the battery, the rails, the jack corner and the hold switch can be checked with the mock.

    /// CLA-129 PR 4: the K.3D.11 shell colors are in the shader: the battery film, the mirror
    /// floor, the thinner ribbons with the battery cable, the black tape and the jack corner. The
    /// PNGs show the shell's inside from the front, near the jack corner and the battery, and
    /// straight on (0°, tilt 20°) for the hold bracket's gold disc.

    /// CLA-129 PR 5: the board's back with its K.3D.11 ports J3, J6 and J2, and the shield with no
    /// tape. The PNGs look at the board's back and the shield from behind, apart.

    /// CLA-129 PR 6: the screen cable as on Jason's screen photo. The PNGs look at the screen
    /// module's back, apart, where the cable bends down to the board.

    /// CLA-150 PR 1 (K.3D.12 items 1 and 3): colour C, with the battery film in the photo's blue,
    /// the battery print at 65% with its small lines and marks, and the drive label at 62%. The
    /// PNGs are the frozen mock's reference poses (`ref_0..2.png`: 300° and 200° at tilt 25, and
    /// 0°), and close views of the battery and the drive label, for the design check.

    /// CLA-150 PR 2 (K.3D.12 item 2): round corners on the foam pad (with its fillets), the
    /// thinner drive bumpers, the steel jack can and the black tape. The PNGs are the frozen
    /// reference poses and close views of the pad, the bumpers and the jack corner.

    /// CLA-150 PR 3 (K.3D.12 item 4): the blue foam is pale sky blue with smooth grain, round
    /// sparkle dots and matte, lighter cut sides. The PNGs are the frozen reference poses and close
    /// views of the pad and the U on the drive lid.

    /// CLA-150 PR 4 (K.3D.12 item 5): the real shadow. One lamp's map, drawn only apart, darkens
    /// the lamp's light on the inside parts; their painted shadows are off then. The closed device
    /// has no map and does not change. The PNGs are the frozen reference poses and close views,
    /// and the same poses with the real shadow off (K.3D.11's painted shadows), for the design check.

    /// CLA-155 (K.3D.13): the prints and the back's etch say Cappy; lines with the copyright sign
    /// keep CappyAI. The PNGs are the frozen K.3D.13 reference poses: the back, and three apart.

    /// Apart, the plate comes 68 pt toward the eye, so the device is wider on screen. The PNGs
    /// show the open pose of PR C (305°, tilt 20°) for the design check.

    /// The open pose with the About screen, as the mock's frames show it, for a 1:1 design check:
    /// `pocket-k3d-apart-305-{half,full}-{silver,black}-about.png`.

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
}
