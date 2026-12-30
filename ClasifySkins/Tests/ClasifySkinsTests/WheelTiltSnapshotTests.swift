import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-229: the iPhone's wheel tips on a ring key press and follows the finger on a turn; the
/// center presses in. Stills of the Pro Max's 308 point wheel on white, for Designer 2's MATCH
/// (`wheel-tilt-*.png` in `SNAPSHOT_DIR`).
extension PocketSnapshotTests {
    static let tiltWheel: CGFloat = 308, tiltPad: CGFloat = 20

    /// CLA-249: a press on a key's label: the wheel tips toward that point.
    func pressLean(_ zone: ClickWheel.Zone) throws -> ClickWheel.Lean {
        let spot = try #require(ClickWheel.labelSpots(size: Self.tiltWheel)[zone])
        return .press(at: spot, size: Self.tiltWheel)
    }

    func renderWheel(_ name: String, pressed: ClickWheel.Zone? = nil, lean: ClickWheel.Lean = .init()) throws -> Snapshot {
        let side = Self.tiltWheel
        let wheel = ClickWheel(
            input: { _ in }, color: .black, catchesScroll: false, pressed: pressed, wheelSize: side,
            buttonRadius: side * PhoneLook.buttonShare / 2, labelSpots: ClickWheel.labelSpots(size: side), flat: .phone, lean: lean)
        let view = wheel.padding(Self.tiltPad).background(Color.white)
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(Snapshot.scale)
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("wheel-tilt-\(name).png"))
        }
        return Snapshot(bitmap: bitmap)
    }

    /// The wheel's edges along its middle lines: how far in from the padding each side starts.
    func edges(_ shot: Snapshot) -> (top: Int, bottom: Int, left: Int, right: Int) {
        let pad = Int(Self.tiltPad), side = Int(Self.tiltWheel), mid = pad + side / 2
        let top = (0..<mid).first { shot.isDark(mid, $0) } ?? 0
        let bottom = (0..<mid).first { shot.isDark(mid, pad * 2 + side - 1 - $0) } ?? 0
        let left = (0..<mid).first { shot.isDark($0, mid) } ?? 0
        let right = (0..<mid).first { shot.isDark(pad * 2 + side - 1 - $0, mid) } ?? 0
        return (top - pad, bottom - pad, left - pad, right - pad)
    }


    /// CLA-239 (Jason 00:22 JST 12-13): the press spot darkens the MENU label too; it is not
    /// drawn under it.

    /// CLA-249: stills for Designer 2's MATCH: a press at the rim, one near the center button
    /// and one on a diagonal. The rim tips most; the one near the center tips least.
}
