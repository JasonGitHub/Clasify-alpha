import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-455 (spec point 8): with hold on the iPhone's wheel stays flat under a finger: no shade, no
/// lean, no smaller center button.
extension PressShadeTests {
    /// A press on each key and a turn, on three wheels: with hold on, every pixel is the untouched wheel's.
    @Test func aTouchWithHoldOnDrawsTheWheelAtRest() throws {
        let turn = ClickWheel.Lean.turn(at: CGPoint(x: Self.side * 0.78, y: Self.side * 0.78), size: Self.side)
        let next = ClickWheel.Lean.press(at: CGPoint(x: Self.side * 0.9, y: Self.side / 2), size: Self.side)
        let touches: [(String, ClickWheel.Zone?, ClickWheel.Lean)] = [("next", .next, next), ("turn", nil, turn), ("center", .center, .init())]
        for (name, flat) in Self.wheels where ["black", "white", "red"].contains(name) {
            func wheel(_ zone: ClickWheel.Zone?, _ lean: ClickWheel.Lean, locked: Bool) -> ClickWheel {
                ClickWheel(
                    input: { _ in }, color: .black, catchesScroll: false, pressed: zone, wheelSize: Self.side, buttonRadius: Self.button,
                    labelSpots: ClickWheel.labelSpots(size: Self.side), flat: flat, pressAreas: .quarters, lean: lean, locked: locked)
            }
            let rest = try draw(wheel(nil, .init(), locked: false))
            #expect(try draw(wheel(nil, .init(), locked: true)) == rest, "\(name): hold alone changes the wheel")
            for (touch, zone, lean) in touches {
                #expect(try draw(wheel(zone, lean, locked: false)) != rest, "\(name), \(touch): the touch shows nothing without hold")
                #expect(try draw(wheel(zone, lean, locked: true), "\(name)-hold-\(touch)") == rest, "\(name), \(touch)")
            }
        }
    }
}

/// The same in a real window, with a pointer on the ring and hold that changes under it.
@MainActor @Suite(.serialized, .windowTurn) struct HoldWheelWindowTests {
    final class Model: ObservableObject { @Published var hold = false }

    struct Scene: View {
        @ObservedObject var model: Model
        var body: some View {
            ClickWheel(
                input: { _ in }, color: .black, catchesScroll: false, labelSpots: ClickWheel.labelSpots(size: ClickWheel.size),
                flat: .phone(parts: .of(.silver)), pressAreas: .quarters, locked: model.hold)
                .background(Color.black)
        }
    }

    @Test func holdUnderAFingerClearsTheShade() async throws {
        let model = Model(), side = ClickWheel.size
        let window = TestWindow.open(size: CGSize(width: side, height: side), Scene(model: model).motionOn())
        defer { window.orderOut(nil); window.close() }
        func pointer(_ type: NSEvent.EventType) async throws {
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: side * 0.86, y: side / 2), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            window.sendEvent(event)
            try await BrightnessFadeTests.wait(0.6)
        }
        /// The window's gray levels, once its animations are over.
        func shot() throws -> [Double] { CoverEdgeTests.Grey(try #require(CoverEdgeTests.windowImage(window), "no window picture")).values }
        try await BrightnessFadeTests.wait(1)
        let rest = try shot()
        /// The largest difference from the untouched wheel, 0 to 255.
        func gap() throws -> Double { zip(try shot(), rest).map { abs($0 - $1) }.max() ?? 255 }
        try await pointer(.leftMouseDown)
        #expect(try gap() > 15, "the press shows nothing without hold")
        model.hold = true
        try await BrightnessFadeTests.wait(0.6)
        #expect(try gap() <= 1, "hold came on under the finger: the shade stays")
        try await pointer(.leftMouseUp)
        try await pointer(.leftMouseDown)
        #expect(try gap() <= 1, "a new touch with hold on")
        try await pointer(.leftMouseUp)
        model.hold = false
        try await BrightnessFadeTests.wait(0.6)
        #expect(try gap() <= 1, "hold off, no finger")
    }
}
