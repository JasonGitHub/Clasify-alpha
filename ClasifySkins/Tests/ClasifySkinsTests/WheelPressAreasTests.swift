import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-248 (Jason 13:57 JST 12-13, iPhone only): the iPhone's ring presses in 4 quarters; the
/// Mac keeps the mockup's label rectangles.
@Suite(.timed) @MainActor struct WheelPressAreasTests {
    static let side: CGFloat = 308, button = side * PhoneLook.buttonShare / 2, mid = side / 2

    /// A point at `degrees` (y down, clockwise from 3 o'clock) and `radius` from the middle.
    static func point(_ degrees: Double, _ radius: CGFloat) -> CGPoint {
        let a = degrees * .pi / 180
        return CGPoint(x: mid + radius * cos(a), y: mid + radius * sin(a))
    }

    static func quarters(_ point: CGPoint) -> ClickWheel.Zone? {
        ClickWheel.zone(at: point, size: side, centerRadius: button, areas: .quarters)
    }

    @Test func eachQuarterPressesItsKey() {
        let r = (Self.button + Self.mid) / 2
        #expect(Self.quarters(Self.point(0, r)) == .next)
        #expect(Self.quarters(Self.point(90, r)) == .play)
        #expect(Self.quarters(Self.point(180, r)) == .prev)
        #expect(Self.quarters(Self.point(270, r)) == .menu)
        // Away from the labels, where the label rectangles press nothing.
        #expect(Self.quarters(Self.point(-40, r)) == .next)
        #expect(Self.quarters(Self.point(50, r)) == .play)
        #expect(Self.quarters(Self.point(140, r)) == .prev)
        #expect(Self.quarters(Self.point(-130, r)) == .menu)
        #expect(ClickWheel.zone(at: Self.point(-40, r), size: Self.side, centerRadius: Self.button) == nil)
    }

    /// A diagonal belongs to the quarter that starts there, going clockwise.
    @Test func theDiagonalsBelongToTheQuarterThatStartsThere() {
        #expect(ClickWheel.quarter(dx: 50, dy: 50) == .play)  // 45 degrees, down right
        #expect(ClickWheel.quarter(dx: -50, dy: 50) == .prev)  // 135, down left
        #expect(ClickWheel.quarter(dx: -50, dy: -50) == .menu)  // 225, up left
        #expect(ClickWheel.quarter(dx: 50, dy: -50) == .next)  // 315, up right
        // Just off each diagonal, on either side.
        #expect(ClickWheel.quarter(dx: 50, dy: 49.9) == .next)
        #expect(ClickWheel.quarter(dx: 49.9, dy: 50) == .play)
        #expect(ClickWheel.quarter(dx: -49.9, dy: 50) == .play)
        #expect(ClickWheel.quarter(dx: -50, dy: 49.9) == .prev)
        #expect(ClickWheel.quarter(dx: -50, dy: -49.9) == .prev)
        #expect(ClickWheel.quarter(dx: -49.9, dy: -50) == .menu)
        #expect(ClickWheel.quarter(dx: 49.9, dy: -50) == .menu)
        #expect(ClickWheel.quarter(dx: 50, dy: -49.9) == .next)
    }

    @Test func theCenterAndTheOuterEdgeStayAsBefore() {
        let mid = Self.mid
        #expect(Self.quarters(CGPoint(x: mid, y: mid)) == .center)
        #expect(Self.quarters(CGPoint(x: mid + Self.button - 0.5, y: mid)) == .center)  // just inside the button
        #expect(Self.quarters(CGPoint(x: mid + Self.button + 0.5, y: mid)) == .next)
        #expect(Self.quarters(CGPoint(x: mid, y: Self.side)) == .play)  // on the wheel's edge
        #expect(Self.quarters(CGPoint(x: mid, y: Self.side + 0.5)) == nil)
        #expect(Self.quarters(CGPoint(x: 1, y: 1)) == nil)  // the box's corner, outside the wheel
    }

    /// The Mac's wheel keeps the mockup's rectangles: the ring between them presses nothing.
    @Test func theMacKeepsTheLabelRectangles() {
        #expect(ClickWheel.zone(at: CGPoint(x: 70, y: 45)) == nil)
        #expect(ClickWheel.zone(at: CGPoint(x: 70, y: 45), areas: .quarters) == .menu)
        #expect(ClickWheel.zone(at: CGPoint(x: 201, y: 112.5)) == .next)
    }

    /// A finger that comes down in a quarter and turns past `clickSlop` turns: no press.
    @Test func aTurnThatStartsInAQuarterIsNoPress() {
        #expect(ClickWheel.press(start: .next, end: .next, moved: 4) == .next)  // a tap with a little slide
        #expect(ClickWheel.press(start: .next, end: .next, moved: ClickWheel.clickSlop) == .next)
        #expect(ClickWheel.press(start: .next, end: .next, moved: ClickWheel.clickSlop + 1) == nil)  // turned and back
        #expect(ClickWheel.press(start: .next, end: .play, moved: 50) == nil)  // a turn into the next quarter
        #expect(ClickWheel.press(start: .next, end: .play, moved: 2) == nil)  // lifted on another key
        #expect(ClickWheel.press(start: nil, end: nil, moved: 0) == nil)
    }
}

/// CLA-248: a debug picture of the iPhone wheel's 4 press quarters (and the center) over the Pro
/// Max's 308 point wheel, for Designer 2's MATCH (`wheel-press-areas.png` in `SNAPSHOT_DIR`).
/// A picture test only: the app draws no zones.
extension PocketSnapshotTests {
    @Test func theIPhoneWheelPressesInFourQuarters() throws {
        let side = WheelPressAreasTests.side, button = WheelPressAreasTests.button, pad: CGFloat = 20
        let tint: [ClickWheel.Zone: Color] = [.next: .red, .play: .green, .prev: .blue, .menu: .yellow, .center: .gray]
        let wheel = ClickWheel(
            input: { _ in }, color: .black, catchesScroll: false, wheelSize: side, buttonRadius: button,
            labelSpots: ClickWheel.labelSpots(size: side), flat: .phone, pressAreas: .quarters)
        let step: CGFloat = 2
        var cells: [(CGRect, Color)] = []
        for x in stride(from: 0, to: side, by: step) {
            for y in stride(from: 0, to: side, by: step) {
                let center = CGPoint(x: x + step / 2, y: y + step / 2)
                guard let zone = ClickWheel.zone(at: center, size: side, centerRadius: button, areas: .quarters),
                      let color = tint[zone] else { continue }
                cells.append((CGRect(x: x, y: y, width: step, height: step), color.opacity(0.45)))
            }
        }
        let zones = Canvas { [cells] context, _ in
            for (rect, color) in cells { context.fill(Path(rect), with: .color(color)) }
        }
        .frame(width: side, height: side)
        let view = wheel.overlay(zones).padding(pad).background(Color.white)
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(Snapshot.scale)
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("wheel-press-areas.png"))
        }
        let shot = Snapshot(bitmap: bitmap)
        func at(_ degrees: Double) -> (r: Int, g: Int, b: Int) {
            let p = WheelPressAreasTests.point(degrees, (button + side / 2) / 2)
            return shot.rgb(Int(pad + p.x), Int(pad + p.y))
        }
        // Each quarter's middle and a point near its edge show its tint.
        for degrees in [0.0, -40, 40] { let c = at(degrees); #expect(c.r > c.g + 40 && c.r > c.b + 40, "next at \(degrees): \(c)") }
        for degrees in [90.0, 50, 130] { let c = at(degrees); #expect(c.g > c.r + 20 && c.g > c.b + 20, "play at \(degrees): \(c)") }
        for degrees in [180.0, 140, -140] { let c = at(degrees); #expect(c.b > c.r + 40 && c.b > c.g + 20, "prev at \(degrees): \(c)") }
        for degrees in [270.0, -50, -130] { let c = at(degrees); #expect(c.r > c.b + 40 && c.g > c.b + 40, "menu at \(degrees): \(c)") }
    }
}
