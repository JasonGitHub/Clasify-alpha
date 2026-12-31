import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-461 (Jason "build" 22:11 JST 12-31): with hold on and a lit screen a press on the wheel looks as
/// with hold off. On the dark screen the wheel stays flat: no shade, no lean, no smaller center button.
extension PressShadeTests {
    /// A press on each key and a turn, on three wheels: hold draws the same pixels as no hold, and the
    /// dark draws the untouched wheel.
    @Test func aTouchWithHoldOnLooksAsAlwaysAndInTheDarkTheWheelIsAtRest() throws {
        let turn = ClickWheel.Lean.turn(at: CGPoint(x: Self.side * 0.78, y: Self.side * 0.78), size: Self.side)
        func press(_ zone: ClickWheel.Zone) -> ClickWheel.Lean { .press(at: ClickWheel.labelSpots(size: Self.side)[zone] ?? .zero, size: Self.side) }
        let touches: [(String, ClickWheel.Zone?, ClickWheel.Lean)] = [
            ("menu", .menu, press(.menu)), ("next", .next, press(.next)), ("turn", nil, turn), ("center", .center, .init()),
        ]
        for (name, flat) in Self.wheels where ["black", "white", "red"].contains(name) {
            func wheel(_ zone: ClickWheel.Zone?, _ lean: ClickWheel.Lean, held: Bool = false, dark: Bool = false) -> ClickWheel {
                ClickWheel(
                    input: { _ in }, color: .black, catchesScroll: false, pressed: zone, wheelSize: Self.side, buttonRadius: Self.button,
                    labelSpots: ClickWheel.labelSpots(size: Self.side), flat: flat, pressAreas: .quarters, lean: lean, held: held, dark: dark)
            }
            let rest = try draw(wheel(nil, .init()))
            #expect(try draw(wheel(nil, .init(), held: true)) == rest, "\(name): hold alone changes the wheel")
            for (touch, zone, lean) in touches {
                let open = try draw(wheel(zone, lean))
                #expect(open != rest, "\(name), \(touch): the touch shows nothing without hold")
                #expect(try draw(wheel(zone, lean, held: true), "\(name)-hold-\(touch)") == open, "\(name), \(touch): hold")
                #expect(try draw(wheel(zone, lean, held: true, dark: true)) == rest, "\(name), \(touch): dark")
            }
        }
    }
}

/// The same in a real window, with a pointer on the ring.
@MainActor @Suite(.serialized, .windowTurn) struct HoldWheelWindowTests {
    final class Model: ObservableObject {
        @Published var hold = false
        @Published var dark = false
        var actions: [Action] = [], downs = 0, lifts = 0
    }

    struct Scene: View {
        @ObservedObject var model: Model
        var body: some View {
            ClickWheel(
                input: { model.actions.append($0) }, color: .black, catchesScroll: false, labelSpots: ClickWheel.labelSpots(size: ClickWheel.size),
                flat: .phone(parts: .of(.silver)), pressAreas: .quarters, holdsCenter: true, held: model.hold, dark: model.dark)
                .environment(\.wheelFeel, WheelFeel(down: { model.downs += 1 }, lift: { model.lifts += 1 }))
                .background(Color.black)
        }
    }

    static let side = ClickWheel.size

    func open(_ model: Model) async throws -> NSWindow {
        let window = TestWindow.open(size: CGSize(width: Self.side, height: Self.side), Scene(model: model).motionOn())
        try await BrightnessFadeTests.wait(1)
        return window
    }

    /// The pointer at `spot`, in the wheel's own points (y down).
    func pointer(_ type: NSEvent.EventType, _ window: NSWindow, _ spot: CGPoint, wait: Double) async throws {
        let event = try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: spot.x, y: Self.side - spot.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
        window.sendEvent(event)
        try await BrightnessFadeTests.wait(wait)
    }

    static let next = CGPoint(x: side * 0.86, y: side / 2), menu = CGPoint(x: side / 2, y: side * 0.14), center = CGPoint(x: side / 2, y: side / 2)

    @Test func thePressShowsWithHoldOnAndTheDarkClearsIt() async throws {
        let model = Model(), window = try await open(model)
        defer { window.orderOut(nil); window.close() }
        /// The window's gray levels, once its animations are over.
        func shot() throws -> [Double] { CoverEdgeTests.Grey(try #require(CoverEdgeTests.windowImage(window), "no window picture")).values }
        let rest = try shot()
        /// The largest difference from the untouched wheel, 0 to 255.
        func gap() throws -> Double { zip(try shot(), rest).map { abs($0 - $1) }.max() ?? 255 }
        try await pointer(.leftMouseDown, window, Self.next, wait: 0.6)
        #expect(try gap() > 15, "the press shows nothing without hold")
        model.hold = true
        try await BrightnessFadeTests.wait(0.6)
        #expect(try gap() > 15, "hold came on under the finger: the shade went")
        try await pointer(.leftMouseUp, window, Self.next, wait: 0.6)
        #expect(try gap() <= 1, "the lift with hold on")
        try await pointer(.leftMouseDown, window, Self.next, wait: 0.6)
        #expect(try gap() > 15, "a new press with hold on shows nothing")
        model.dark = true
        try await BrightnessFadeTests.wait(0.6)
        #expect(try gap() <= 1, "the dark came under the finger: the shade stays")
        try await pointer(.leftMouseUp, window, Self.next, wait: 0.2)
        try await pointer(.leftMouseDown, window, Self.next, wait: 0.6)
        #expect(try gap() <= 1, "a touch in the dark")
        try await pointer(.leftMouseUp, window, Self.next, wait: 0.6)
    }

    /// With hold on a long press is a press: one firm tap, one lift, and the key's own action at the
    /// lift (which clicks, and which the phone drops). With hold off MENU's and the center's hold fires.
    @Test func aLongPressWithHoldOnIsAPress() async throws {
        for (spot, press, long) in [(Self.menu, Action.menu, Action.holdHome), (Self.center, .select, .holdCenter)] {
            for hold in [true, false] {
                let model = Model()
                model.hold = hold
                let window = try await open(model)
                defer { window.orderOut(nil); window.close() }
                try await pointer(.leftMouseDown, window, spot, wait: ClickWheel.keyHoldTime + 0.4)
                try await pointer(.leftMouseUp, window, spot, wait: 0.3)
                #expect(model.actions == [hold ? press : long], "\(press), hold \(hold)")
                #expect(model.downs == 1 && model.lifts == 1, "\(press), hold \(hold): \(model.downs) down, \(model.lifts) up")
            }
        }
    }

    /// A turn with hold on: the firm tap at the touch, and nothing at the lift. No key's action.
    @Test func aTurnWithHoldOnGivesOnlyTheFirmTap() async throws {
        for hold in [true, false] {
            let model = Model()
            model.hold = hold
            let window = try await open(model)
            defer { window.orderOut(nil); window.close() }
            func spot(_ degrees: Double) -> CGPoint {
                let a: Double = degrees * Double.pi / 180
                let r: CGFloat = Self.side * 0.36, middle: CGFloat = Self.side / 2
                let x: CGFloat = r * CGFloat(cos(a)), y: CGFloat = r * CGFloat(sin(a))
                return CGPoint(x: middle + x, y: middle + y)
            }
            try await pointer(.leftMouseDown, window, spot(0), wait: 0.1)
            for step in 1...6 { try await pointer(.leftMouseDragged, window, spot(Double(step) * 12), wait: 0.05) }
            try await pointer(.leftMouseUp, window, spot(72), wait: 0.3)
            #expect(model.downs == 1 && model.lifts == (hold ? 0 : 1), "hold \(hold): \(model.downs) down, \(model.lifts) up")
            #expect(model.actions.contains(.wheel(1)) && !model.actions.contains(.next), "hold \(hold): \(model.actions)")
        }
    }
}

/// CLA-461, for Designer 3's check: hold on with MENU, next and the center pressed, in the whole skin:
/// `build-held-<phone>-<body>-<key>.png`. The wheel is the one of a press with hold off, pixel for pixel.
extension PocketSnapshotTests {
    @Test(arguments: [BodyBuild.silver, .graphite, .invisible])
    func holdPicturesOfThePresses(build: BodyBuild) throws {
        let phone = Self.phones[2], wheel = buildLook(phone).wheel
        let area = BuildArea.screen(CGRect(x: 0, y: wheel.minY, width: phone.size.width, height: wheel.height))
        let rest = try buildShot(holdState(build, on: true), phone, scale: 3)
        for (name, zone) in [("menu", ClickWheel.Zone.menu), ("next", .next), ("center", .center)] {
            let held = try buildShot(holdState(build, on: true), phone, pressed: zone, scale: 3)
            let open = try buildShot(holdState(build, on: false), phone, pressed: zone, scale: 3)
            #expect(try differing(held, open, area, scale: 3) == 0, "\(name): hold changes the press")
            #expect(try differing(held, rest, area, scale: 3) > 500, "\(name): the press does not show")
            var dark = holdState(build, on: true)
            dark.backlightDark = true
            #expect(try differing(buildShot(dark, phone, pressed: zone, scale: 3), buildShot(dark, phone, scale: 3), area, scale: 3) == 0,
                    "\(name): the press shows in the dark")
            try saveBuild(held, "held-\(phone.name)-\(Self.buildName(build))-\(name)")
        }
    }
}
