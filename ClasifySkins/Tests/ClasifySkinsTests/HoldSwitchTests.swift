import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-455: the hold switch on the iPhone's body. The pictures for Designer 3's check go to
/// `SNAPSHOT_DIR` as `build-hold-<phone>-<body>-<on, off or hidden>.png`, at the phone's own pixels.
extension PocketSnapshotTests {
    private static func upright(_ name: String, _ width: CGFloat, _ height: CGFloat, top: CGFloat) -> Phone {
        Phone(name: name, size: CGSize(width: width, height: height), safe: EdgeInsets(top: top, leading: 0, bottom: 34, trailing: 0))
    }
    /// The spec's phones, then the other widths with an island and two phones with the wide notch.
    static let holdPhones = [phones[2], upright("pro", 402, 874, top: 62), phones[1], upright("16e", 390, 844, top: 47), phones[0], duoOuter]
    static let otherHoldPhones = [upright("air", 420, 912, top: 68), upright("plus", 430, 932, top: 59),
                                  upright("xs", 375, 812, top: 44), upright("11", 414, 896, top: 48)]

    func holdPlace(_ phone: Phone) -> HoldSwitch.Place {
        .init(size: phone.size, safe: phone.safe, short: phone.name == Self.duoOuter.name, screen: buildScreen(phone),
              wordBesideNotch: phone.name == "16e")
    }

    func holdState(_ build: BodyBuild, on: Bool, shown: Bool = true) -> AppState {
        var s = with(build, darkModePhone(sel: 1))
        s.hold = on
        s.holdSwitchShown = shown
        return s
    }

    private func holdShot(_ state: AppState, _ phone: Phone, scale: CGFloat) throws -> NSBitmapImageRep {
        try buildPicture(PocketSkin(state: shaped(state, phone), interactive: false, phone: true)
            .environment(\.colorScheme, .light).environment(\.wordBesideNotch, phone.name == "16e"), phone, scale: scale)
    }

    @Test(arguments: [BodyBuild.invisible, .white, .graphite, .silver])
    func holdPicturesOnOffAndHidden(build: BodyBuild) throws {
        for phone in Self.holdPhones + Self.otherHoldPhones {
            let scale: CGFloat = phone.name == "se" ? 2 : 3, place = holdPlace(phone)
            let on = try holdShot(holdState(build, on: true), phone, scale: scale)
            let off = try holdShot(holdState(build, on: false), phone, scale: scale)
            let hidden = try holdShot(holdState(build, on: false, shown: false), phone, scale: scale)
            for (shot, name) in [(on, "on"), (off, "off"), (hidden, "hidden")] {
                if name == "hidden", phone.name != "pro-max" { continue }
                try saveBuild(shot, "hold-\(phone.name)-\(Self.buildName(build))-\(name)")
            }
            // Hide takes only the switch away: under the screen's top, no pixel moves.
            let below = BuildArea.screen(CGRect(x: 0, y: buildScreen(phone).minY, width: phone.size.width,
                                                height: phone.size.height - buildScreen(phone).minY))
            #expect(try differing(off, hidden, below, scale: scale) == 0, "\(phone.name): something under the switch moved")
            #expect(try differing(off, hidden, scale: scale) > 1000, "\(phone.name): no switch")
            // The orange shows at the slot's left with hold on, and only then.
            let orange = CGPoint(x: place.slot.minX + 5 * place.scale, y: place.slot.midY)
            let isOrange = try [on, off].map { try holdPixel($0, orange, scale) }.map { $0[0] > 180 && $0[1] < 130 && $0[2] < 70 }
            #expect(isOrange == [true, false], "\(phone.name)")
        }
    }

    private func holdPixel(_ shot: NSBitmapImageRep, _ at: CGPoint, _ scale: CGFloat) throws -> [UInt8] {
        let (w, h) = (shot.pixelsWide, shot.pixelsHigh)
        let image = try #require(shot.cgImage)
        let bytes = try #require(K3DRimTests.rgba(image, w, h))
        let start = (Int(at.y * scale) * w + Int(at.x * scale)) * 4
        return Array(bytes[start..<start + 3])
    }

    /// The album screen of a phone on its side has no body, so no switch: hold, Show and Hide draw the same.
    @Test func theSidewaysScreenHasNoHoldSwitch() throws {
        let side = Phone(name: "side", size: CGSize(width: 956, height: 440), safe: EdgeInsets(top: 0, leading: 62, bottom: 21, trailing: 62))
        func shot(shown: Bool) throws -> NSBitmapImageRep {
            var s = holdState(.silver, on: false, shown: shown)
            _ = reduce(&s, .screenShape(.wide), Dependencies(now: { 100 }, random: { _ in 0 }))
            try #require(s.innerShows)
            return try buildShot(s, side)
        }
        try expectEqual(shot(shown: true), shot(shown: false), "hold-side")
    }

    /// The spec's table, in points of the phone.
    @Test func theHoldSwitchIsAtTheSpecsPlaces() {
        let table: [(phone: String, left: Double, center: Double, scale: Double, gap: Double, letters: Double)] = [  // gap 0: no word
            ("pro-max", 42, 32, 1, 8, 1), ("pro", 33.5, 31.7, 0.914, 8, 1), ("16e", 21.7, 23.4, 0.84, 5.5, 1),
            ("se", 31, 15.6, 0.852, 8, 1.12), ("duo-outer", 78.4, 21, 0.88, 8, 1.1),
            // The Pro's and the Pro Max's places, in scale with the width.
            ("16", 32.75, 30.99, 0.8935, 8, 1), ("air", 35, 33.12, 0.9549, 8, 1), ("plus", 41.05, 31.27, 0.9773, 8, 1),
            // The wide notch: the 16e's place in scale with the width, with no word.
            ("xs", 20.87, 22.5, 0.8077, 0, 0), ("11", 23.04, 24.84, 0.8917, 0, 0),
        ]
        for row in table {
            guard let phone = (Self.holdPhones + Self.otherHoldPhones).first(where: { $0.name == row.phone }) else {
                Issue.record("no phone \(row.phone)")
                continue
            }
            let place = holdPlace(phone)
            let got: [Double] = [place.slot.minX, place.slot.midY, place.scale, place.word?.gap ?? 0, place.word?.letters ?? 0].map { Double($0) }
            let want: [Double] = [row.left, row.center, row.scale, row.gap, row.letters]
            for (a, b) in zip(got, want) { #expect(abs(a - b) < 0.01, "\(row.phone): \(got)") }
        }
    }

    /// The touch area holds the slot, and is never over the screen, its border or the wheel.
    @Test func theHoldSwitchsTouchAreaIsClearOfTheScreenAndTheWheel() {
        #expect(HoldSwitch.border == PhoneBezel.blackWidth)
        for phone in Self.holdPhones + Self.otherHoldPhones {
            let place = holdPlace(phone), look = buildLook(phone)
            #expect(place.touch.contains(place.slot), "\(phone.name)")
            #expect(place.touch.minX >= 0 && place.touch.minY >= 0 && place.touch.maxX <= phone.size.width, "\(phone.name)")
            #expect(place.touch.maxY <= look.screen.minY - PhoneBezel.blackWidth, "\(phone.name)")
            #expect(!place.touch.intersects(look.wheel), "\(phone.name)")
        }
        #expect(holdPlace(Self.phones[2]).touch == CGRect(x: 30, y: 8, width: 122, height: 48))
    }

    /// What a finger sends: `x` are its places on the way, in points at 100 %. "down" are the changes
    /// with the finger still on the switch, "up" the one at the lift.
    private func finger(from: Bool, _ x: CGFloat...) -> (down: [Bool], up: Bool?) {
        var drag = HoldSwitch.Drag(from: from)
        let down = x.compactMap { drag.move(to: $0) }
        return (down, drag.lift())
    }

    /// CLA-461: on or off, a tap leaves hold as it is.
    @Test(arguments: [false, true]) func aTapNeverChangesHold(on: Bool) {
        let still = finger(from: on), trembles = finger(from: on, 1, -2.9, 2.9)
        #expect(still.down.isEmpty && still.up == nil)
        #expect(trembles.down.isEmpty && trembles.up == nil)
    }

    @Test func holdChangesWhenTheSliderReachesTheEndWithTheFingerDown() {
        let on = finger(from: false, 5, 11), far = finger(from: false, 5, 40, 41)
        #expect(on.down == [true] && on.up == nil)
        #expect(far.down == [true] && far.up == nil)  // once, however far the finger goes
        let off = finger(from: true, -5, -11, -30)
        #expect(off.down == [false] && off.up == nil)
    }

    @Test func draggedBackInTheSameTouchItChangesBack() {
        let back = finger(from: false, 11, 5, 0), again = finger(from: true, -11, 0, -11)
        #expect(back.down == [true, false] && back.up == nil)
        #expect(again.down == [false, true, false] && again.up == nil)
    }

    @Test func letGoPartWayItGoesToTheNearerEnd() {
        // It sends only if that changes hold.
        let over = finger(from: false, 5.6), under = finger(from: false, 5.4)
        #expect(over.down.isEmpty && over.up == true)
        #expect(under.down.isEmpty && under.up == nil)
        let offOver = finger(from: true, -5.6), offUnder = finger(from: true, -5.4)
        #expect(offOver.down.isEmpty && offOver.up == false)
        #expect(offUnder.down.isEmpty && offUnder.up == nil)
        // After it reached On in this touch: near On it stays, near Off it changes back at the lift.
        let stays = finger(from: false, 11, 6), returns = finger(from: false, 11, 4)
        #expect(stays.down == [true] && stays.up == nil)
        #expect(returns.down == [true] && returns.up == false)
        // The wrong way, or out a little and back, changes nothing.
        let wrong = finger(from: false, -20), little = finger(from: false, 4, 0)
        #expect(wrong.down.isEmpty && wrong.up == nil)
        #expect(little.down.isEmpty && little.up == nil)
    }

    @Test func theSliderStaysUnderTheFinger() {
        var drag = HoldSwitch.Drag(from: false)
        let places: [CGFloat] = [5.5, 11, 30, -4].map { _ = drag.move(to: $0); return drag.t }
        #expect(places == [0.5, 1, 1, 0])
    }

    @Test func onlyPhonesWithARoomyNotchHaveTheWord() {
        #expect(NotchRoom.models.contains("iPhone17,5"))  // 16e
        // XS, XR, 11, 11 Pro, 12, 12 Pro Max, 13 mini, and a name that nobody knows.
        for model in ["iPhone11,2", "iPhone11,8", "iPhone12,1", "iPhone12,3", "iPhone13,2", "iPhone13,4", "iPhone14,4", "iPhone99,9"] {
            #expect(!NotchRoom.models.contains(model), "\(model)")
        }
    }

    @Test func theSwitchIsMadeOfTheShellsMaterial() {
        #expect(HoldSwitch.Look(.black) == .invisible)
        #expect(HoldSwitch.Look(.white) == .white)
        #expect(HoldSwitch.Look(.graphite) == .black)
        #expect(HoldSwitch.Look(.silver) == .silver)
        #expect(HoldSwitch.Look.allCases.map(\.orange) == ["orange", "orange", "orange-silver", "orange-silver"])  // CLA-465
        #expect(HoldSwitch.pictures.count == 10)
    }
}

/// CLA-461: a pointer on the switch of a whole phone in a real window: what the skin sends. The reducer
/// gets it. The phone's own gates (`WakeGate`, `HoldGate`) are not here; ClasifyCore tests them.
@MainActor @Suite(.serialized, .windowTurn) struct HoldSwitchWindowTests {
    @MainActor final class Rig: ObservableObject {
        @Published var state: AppState
        var sent: [Action] = []
        private let phone = PocketSnapshotTests.phones[0]
        private var window: NSWindow!

        struct Scene: View {
            @ObservedObject var rig: Rig
            var body: some View {
                PocketSkin(phoneState: rig.state) { action in
                    rig.sent.append(action)
                    _ = reduce(&rig.state, action, Dependencies(now: { 200 }, random: { _ in 0 }))
                }
            }
        }

        init(hold: Bool, dark: Bool) {
            let tests = PocketSnapshotTests()
            state = tests.shaped(tests.holdState(.silver, on: hold), phone)
            state.backlightDark = dark
            window = TestWindow.open(size: phone.size, Scene(rig: self).environment(\.phoneSafeArea, phone.safe).motionOn())
        }

        func close() { window.orderOut(nil); window.close() }

        /// A pointer event, `x` points at 100 % from the middle of the slot.
        func pointer(_ type: NSEvent.EventType, _ x: CGFloat = 0) async throws {
            let place = PocketSnapshotTests().holdPlace(phone)
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: place.slot.midX + x * place.scale, y: phone.size.height - place.slot.midY), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            window.sendEvent(event)
            try await BrightnessFadeTests.wait(0.3)
        }
    }

    @Test func onTheDarkScreenATapOnlyLightsIt() async throws {
        let rig = Rig(hold: true, dark: true)
        defer { rig.close() }
        try await BrightnessFadeTests.wait(1)
        try await rig.pointer(.leftMouseDown)
        #expect(rig.sent == [.wake])  // at the touch, not at the lift
        try await rig.pointer(.leftMouseUp)
        #expect(rig.sent == [.wake])
        #expect(rig.state.hold && !rig.state.backlightDark)
    }

    @Test func onTheDarkScreenASlideInTheSameTouchTurnsHoldOff() async throws {
        let rig = Rig(hold: true, dark: true)
        defer { rig.close() }
        try await BrightnessFadeTests.wait(1)
        try await rig.pointer(.leftMouseDown)
        try await rig.pointer(.leftMouseDragged, -6)
        try await rig.pointer(.leftMouseDragged, -14)
        #expect(rig.sent == [.wake, .setHold(false)])  // with the finger still down
        try await rig.pointer(.leftMouseUp, -14)
        #expect(rig.sent == [.wake, .setHold(false)])
        #expect(!rig.state.hold && !rig.state.backlightDark)
    }

    @Test(arguments: [false, true]) func onTheLitScreenOnlyASlideChangesHold(hold: Bool) async throws {
        let rig = Rig(hold: hold, dark: false)
        defer { rig.close() }
        try await BrightnessFadeTests.wait(1)
        try await rig.pointer(.leftMouseDown)
        try await rig.pointer(.leftMouseUp)
        #expect(rig.sent == [.wake] && rig.state.hold == hold)
        let end: CGFloat = hold ? -14 : 14
        try await rig.pointer(.leftMouseDown)
        try await rig.pointer(.leftMouseDragged, end)
        try await rig.pointer(.leftMouseUp, end)
        #expect(rig.sent == [.wake, .wake, .setHold(!hold)] && rig.state.hold == !hold)  // one wake for each touch
    }
}
