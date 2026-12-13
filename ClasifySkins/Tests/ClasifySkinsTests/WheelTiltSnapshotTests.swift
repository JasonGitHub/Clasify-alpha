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

    @Test func theIPhoneWheelTipsOnAPressAndFollowsATurn() throws {
        let rest = edges(try renderWheel("rest"))
        #expect(abs(rest.top - rest.bottom) <= 1 && abs(rest.left - rest.right) <= 1, "rest \(rest)")

        // MENU pressed: the top goes away from the eye, so it moves in; the bottom comes nearer.
        let menu = edges(try renderWheel("press-menu", pressed: .menu, lean: try pressLean(.menu)))
        #expect(menu.top >= menu.bottom + 2, "menu \(menu)")
        #expect(abs(menu.left - menu.right) <= 1, "menu \(menu)")

        // Next pressed: the right side goes away.
        let next = edges(try renderWheel("press-next", pressed: .next, lean: try pressLean(.next)))
        #expect(next.right >= next.left + 2, "next \(next)")

        // A turn with the finger at about 2 o'clock: the wheel tips toward it.
        let r = Self.tiltWheel / 2 * 0.8, a = -30.0 * .pi / 180
        let finger = CGPoint(x: Self.tiltWheel / 2 + r * cos(a), y: Self.tiltWheel / 2 + r * sin(a))
        let turn = edges(try renderWheel("turn", lean: .turn(at: finger, size: Self.tiltWheel)))
        #expect(turn.right > turn.left && turn.top > turn.bottom, "turn \(turn)")

        // The center pressed: smaller (its edge 54 points out is the ring now); the wheel does not tip.
        let center = try renderWheel("press-center", pressed: .center)
        let mid = Int(Self.tiltPad + Self.tiltWheel / 2), button = Int(Self.tiltWheel * PhoneLook.buttonShare / 2)
        let atRest = try renderWheel("rest")
        let edgeX = mid + button - 1
        let pressedEdge = center.rgb(edgeX, mid), restEdge = atRest.rgb(edgeX, mid)
        #expect(pressedEdge.r > restEdge.r + 4, "center edge \(pressedEdge) at rest \(restEdge)")
        let c = edges(center)
        #expect(abs(c.top - c.bottom) <= 1 && abs(c.left - c.right) <= 1, "center \(c)")
    }

    /// CLA-239 (Jason 00:22 JST 12-13): the press spot darkens the MENU label too; it is not
    /// drawn under it.
    @Test func thePressSpotDarkensTheLabelOnItsSide() throws {
        let spot = try #require(ClickWheel.labelSpots(size: Self.tiltWheel)[.menu])
        func brightest(_ shot: Snapshot) -> Int {
            let x0 = Int(Self.tiltPad + spot.x) - 22, y0 = Int(Self.tiltPad + spot.y) - 9
            var top = 0
            for x in x0...(x0 + 44) { for y in y0...(y0 + 18) { let c = shot.rgb(x, y); top = max(top, c.r + c.g + c.b) } }
            return top / 3
        }
        let rest = brightest(try renderWheel("rest")), pressed = brightest(try renderWheel("press-menu", pressed: .menu, lean: try pressLean(.menu)))
        #expect(pressed + 15 < rest, "MENU at rest \(rest), pressed \(pressed)")
    }

    /// CLA-249: stills for Designer 2's MATCH: a press at the rim, one near the center button
    /// and one on a diagonal. The rim tips most; the one near the center tips least.
    @Test func thePressTipsTowardTheFingerMoreNearTheRim() throws {
        let side = Self.tiltWheel, r = side / 2, button = side * PhoneLook.buttonShare / 2
        func at(_ degrees: Double, _ out: CGFloat) -> CGPoint {
            let a = degrees * .pi / 180
            return CGPoint(x: r + out * cos(a), y: r + out * sin(a))
        }
        let rim = at(0, r - 4), inner = at(0, button + 6), diagonal = at(-45, r * 0.75)
        let rimShot = edges(try renderWheel("press-rim", pressed: .next, lean: .press(at: rim, size: side)))
        let innerShot = edges(try renderWheel("press-inner", pressed: .next, lean: .press(at: inner, size: side)))
        let diagonalShot = edges(try renderWheel("press-diagonal", pressed: .next, lean: .press(at: diagonal, size: side)))
        #expect(rimShot.right - rimShot.left > innerShot.right - innerShot.left, "rim \(rimShot) inner \(innerShot)")
        #expect(diagonalShot.right > diagonalShot.left && diagonalShot.top > diagonalShot.bottom, "diagonal \(diagonalShot)")
    }
}
