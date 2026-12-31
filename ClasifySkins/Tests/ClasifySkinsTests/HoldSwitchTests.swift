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
    /// The spec's phones, then the other widths with an island.
    static let holdPhones = [phones[2], upright("pro", 402, 874, top: 62), phones[1], upright("16e", 390, 844, top: 47), phones[0], duoOuter]
    static let otherHoldPhones = [upright("air", 420, 912, top: 68), upright("plus", 430, 932, top: 59)]

    func holdPlace(_ phone: Phone) -> HoldSwitch.Place {
        .init(size: phone.size, safe: phone.safe, short: phone.name == Self.duoOuter.name, screen: buildScreen(phone))
    }

    func holdState(_ build: BodyBuild, on: Bool, shown: Bool = true) -> AppState {
        var s = with(build, darkModePhone(sel: 1))
        s.hold = on
        s.holdSwitchShown = shown
        return s
    }

    @Test(arguments: [BodyBuild.invisible, .graphite, .silver])
    func holdPicturesOnOffAndHidden(build: BodyBuild) throws {
        for phone in Self.holdPhones + Self.otherHoldPhones {
            let scale: CGFloat = phone.name == "se" ? 2 : 3, place = holdPlace(phone)
            let on = try buildShot(holdState(build, on: true), phone, scale: scale)
            let off = try buildShot(holdState(build, on: false), phone, scale: scale)
            let hidden = try buildShot(holdState(build, on: false, shown: false), phone, scale: scale)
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
        let bytes = try #require(K3DRimTests.rgba(try #require(shot.cgImage), w, h))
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
        let table: [(phone: String, left: Double, center: Double, scale: Double, gap: Double, letters: Double)] = [
            ("pro-max", 42, 32, 1, 8, 1), ("pro", 33.5, 31.7, 0.914, 8, 1), ("16e", 21.7, 23.4, 0.84, 5.5, 1),
            ("se", 31, 15.6, 0.852, 8, 1.12), ("duo-outer", 78.4, 21, 0.88, 8, 1.1),
            // The Pro's and the Pro Max's places, in scale with the width.
            ("16", 32.75, 30.99, 0.8935, 8, 1), ("air", 35, 33.12, 0.9549, 8, 1), ("plus", 41.05, 31.27, 0.9773, 8, 1),
        ]
        for row in table {
            guard let phone = (Self.holdPhones + Self.otherHoldPhones).first(where: { $0.name == row.phone }) else {
                Issue.record("no phone \(row.phone)")
                continue
            }
            let place = holdPlace(phone)
            let got: [Double] = [place.slot.minX, place.slot.midY, place.scale, place.gap, place.letters].map { Double($0) }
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

    @Test func aTapChangesHold() {
        for on in [false, true] {
            var finger = HoldSwitch.Drag(from: on)
            #expect(finger.end == !on)
            finger.move(to: 2.9)  // a finger that trembles is still a tap, and the slider stays
            #expect(finger.end == !on && finger.t == (on ? 1 : 0))
        }
    }

    @Test func aDragGoesToTheNearerEnd() {
        /// `x`: the finger's places on its way, in points; the last is the lift.
        func end(from: Bool, _ x: CGFloat...) -> Bool {
            var finger = HoldSwitch.Drag(from: from)
            for x in x { finger.move(to: x) }
            return finger.end
        }
        #expect(end(from: false, 11) && end(from: false, 40) && end(from: false, 5.6))
        #expect(!end(from: false, 5.4) && !end(from: false, -20))
        #expect(!end(from: true, -11) && !end(from: true, -40) && !end(from: true, -5.6))
        #expect(end(from: true, -5.4) && end(from: true, 20))
        // Out and back again is no tap: it stays.
        #expect(!end(from: false, 11, 0) && end(from: true, -11, 0))
    }

    @Test func theSliderStaysUnderTheFinger() {
        var finger = HoldSwitch.Drag(from: false)
        let places: [CGFloat] = [5.5, 11, 30, -4].map { finger.move(to: $0); return finger.t }
        #expect(places == [0.5, 1, 1, 0])
    }

    @Test func theSwitchIsMadeOfTheShellsMaterial() {
        #expect(HoldSwitch.Look(.black) == .invisible)
        #expect(HoldSwitch.Look(.graphite) == .black)
        #expect(HoldSwitch.Look(.silver) == .silver)
        #expect(HoldSwitch.pictures.count == 7)
    }
}
