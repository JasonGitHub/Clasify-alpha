import AppKit
import ClasifyCore
import Foundation
import Metal
import Testing
import simd

@testable import ClasifySkins

/// CLA-119: the 3D is drawn at 2x over the body's rect only, then filtered 2:1 (mock K.3D.8's
/// canvas). The rect must hold the body at every pose, or the body is cut.
@Suite @MainActor struct K3DSupersampleTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }
    /// The window's room round the device on About (`K3DFlipView`'s margins are about this).
    static let room = 120.0
    var size: CGSize { CGSize(width: PocketSkin.size.width + 2 * Self.room, height: PocketSkin.size.height + 2 * Self.room) }
    var center: CGPoint { CGPoint(x: size.width / 2, y: size.height / 2) }

    /// The poses the app draws: turns, the arrival (lift, scale, from −120°), the showroom's
    /// tilt, and Take apart at its open pose.
    nonisolated static let poses: [K3DPose] = [
        K3DPose(), K3DPose(angle: 30), K3DPose(angle: 90, lift: 70), K3DPose(angle: 180), K3DPose(angle: 270, lift: 70),
        K3DPose(angle: -120, lift: 70, scale: 0.55), K3DPose(angle: -60, scale: 0.8), K3DPose(angle: 8, tilt: 6),
        K3DPose(angle: 200, tilt: -6), K3DPose(angle: 305, tilt: 20, ex: 1), K3DPose(angle: 305, tilt: 20, ex: 0.15),
        K3DPose(angle: 90, tilt: 20, ex: 1), K3DPose(angle: 180, tilt: -20, ex: 0.5),
        K3DPose(angle: 30, ex: 0.002), K3DPose(angle: 30, ex: 0.0021),
    ]

    /// Every point of the mesh, moved as the vertex shader moves it, falls inside the rect.

    func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    /// Drawn, the body never touches the rect's edge: the rect's outermost pixels stay clear.

    /// For the compare with mock K.3D.8 (Designer 1): the device alone at 2x, 520 x 720 points
    /// like the mock's canvas, at the reference poses, Silver and Black.

    /// CLA-123, K.3D.10 design check (About thread): Silver and Black at back 180, 150 and 205,
    /// side 110 and front 35 and 55, and the 2D-3D handover at 0, 1, 2 and 3° with the live
    /// screen and the 2D layer, as the mock's canvas, 520 x 720 points at 2x.

    func save(_ bytes: [UInt8], _ size: CGSize, _ name: String) {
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
}
