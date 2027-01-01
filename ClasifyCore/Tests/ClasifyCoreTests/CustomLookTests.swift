import Testing
@testable import ClasifyCore

/// CLA-408: the color rules of Custom (Designer 2's body-build-spec.md). The expected codes come
/// from the approved mock's own formulas, run on the same colors.
@Suite struct CustomLookTests {
    func color(_ hue: Double, _ strength: Double, _ brightness: Double) -> BodyColor {
        BodyColor(hue: hue, strength: strength, brightness: brightness)
    }

    @Test func aCodeComesBackExactly() {
        let parts = Array(stride(from: UInt32(0), through: 255, by: 15))
        var wrong: [UInt32] = []
        for r in parts { for g in parts { for b in parts {
            let code = r << 16 | g << 8 | b
            if BodyColor(code: code).code != code { wrong.append(code) }
        } } }
        for old in CustomLook.oldWheels {
            for code in [old.top, old.marks] where BodyColor(code: code).code != code { wrong.append(code) }
        }
        #expect(wrong.isEmpty)
    }

    @Test func codesOfTheMainColorsAndGreys() {
        #expect(BodyColor(code: 0xff0000) == color(0, 100, 100))
        #expect(BodyColor(code: 0x00ff00) == color(120, 100, 100))
        #expect(BodyColor(code: 0x0000ff) == color(240, 100, 100))
        #expect(BodyColor(code: 0xffffff) == color(0, 0, 100))
        #expect(BodyColor(code: 0) == color(0, 0, 0))
        #expect(BodyColor.start.code == 0x363b4f)
    }

    @Test func aNumberOutsideTheRangeStillGivesAColor() {
        #expect(color(0, 100, 250).code == 0xff0000 && color(0, 250, 100).code == 0xff0000)
        #expect(color(0, 100, -50).code == 0 && color(0, -50, 100).code == 0xffffff)
        for bad in [Double.nan, .infinity, -.infinity] {
            #expect(color(bad, 100, 100).code == 0xff0000)
            #expect(color(120, bad, 100).code == 0xffffff)
            #expect(color(120, 100, bad).code == 0)
        }
        for hue in [-1e300, -90, 360, 1e300] { #expect(color(hue, 100, 100).code <= 0xffffff) }
    }

    // MARK: The wheel

    @Test func colorGoes7AndAHalfDegreesAndWrapsBothWays() {
        let c = color(0, 60, 50)
        #expect(c.turned(.color, by: 1) == color(7.5, 60, 50))
        #expect(c.turned(.color, by: -1) == color(352.5, 60, 50))
        #expect(color(352.5, 60, 50).turned(.color, by: 2) == color(7.5, 60, 50))
        #expect(c.turned(.color, by: 48) == c)
        #expect(c.turned(.color, by: -97) == color(352.5, 60, 50))
        #expect(c.turned(.color, by: 0) == c)
    }

    @Test func strengthAndBrightnessGo4PercentAndStopAtTheEnds() {
        let c = color(90, 60, 50)
        #expect(c.turned(.strength, by: 1) == color(90, 64, 50))
        #expect(c.turned(.strength, by: -2) == color(90, 52, 50))
        #expect(c.turned(.brightness, by: 1) == color(90, 60, 56))  // on whole 4 % places
        #expect(c.turned(.strength, by: 30) == color(90, 100, 50))
        #expect(c.turned(.strength, by: -30) == color(90, 0, 50))
        #expect(c.turned(.brightness, by: 30) == color(90, 60, 100))
        #expect(c.turned(.brightness, by: -30) == color(90, 60, 0))
        #expect(color(90, 100, 0).turned(.strength, by: 1) == color(90, 100, 0))
        #expect(color(90, 100, 0).turned(.brightness, by: -1) == color(90, 100, 0))
        #expect(BodyColor.start.turned(.brightness, by: 0) == .start)
    }

    @Test func aTurnOfColorShowsOnAGreyWhiteOrBlackWheel() {
        #expect(color(0, 0, 100).turned(.color, by: 1) == color(7.5, 60, 100))
        #expect(color(0, 0, 0).turned(.color, by: 1) == color(7.5, 60, 50))
        #expect(color(0, 14.9, 19.9).turned(.color, by: 1) == color(7.5, 60, 50))
        #expect(color(0, 15, 20).turned(.color, by: 1) == color(7.5, 15, 20))
        // Only the Color bar does this.
        #expect(color(0, 0, 0).turned(.strength, by: 1) == color(0, 4, 0))
        #expect(color(0, 0, 0).turned(.brightness, by: 1) == color(0, 0, 4))
    }

    // MARK: The look

    @Test(arguments: [
        (0, 0, 0, 0x000000, 0x000000, 0xc7c7c7), (0, 0, 100, 0xffffff, 0xdbdbdb, 0x424242),
        (0, 0, 52, 0x858585, 0x727272, 0x232323), (0, 100, 96, 0xf50000, 0xd30000, 0xfdc7c7),
        (120, 60, 50, 0x338033, 0x2c6e2c, 0xd2e3d2), (232.5, 32, 32, 0x373b52, 0x2f3347, 0xd3d4d9),
        (45, 80, 88, 0xe0b42d, 0xc19b27, 0x3a2f0c), (187.5, 48, 48, 0x40737a, 0x376369, 0xd5e0e2),
    ] as [(Double, Double, Double, UInt32, UInt32, UInt32)])
    func aNewColorAsInTheMock(h: Double, s: Double, v: Double, top: UInt32, bottom: UInt32, marks: UInt32) {
        var body = CustomBody(wheel: color(h, s, v))
        #expect(body.look == WheelLook(top: top, bottom: bottom, marks: marks, flush: false))
        for shell in [BodyShell.graphite, .silver] {
            body.shell = shell
            // CLA-445: pure white on metal is the Mac's silver wheel.
            let auto = top == 0xffffff ? 0x8d939a : marks
            #expect(body.look == WheelLook(top: top, bottom: top, marks: auto, flush: true))
            #expect(body.shownText.code == auto)
            var own = body
            own.text = BodyColor(code: 0x202020)
            #expect(own.look.marks == 0x202020, "the person's own color stays")
        }
        body.shell = .white  // CLA-467: White draws the wheel as Invisible
        #expect(body.look == WheelLook(top: top, bottom: bottom, marks: marks, flush: false) && body.shownText.code == marks)
    }

    @Test func autoTextTurnsDarkAboveALuminanceOf02() {
        #expect(CustomLook.luminance(0) == 0)
        #expect(abs(CustomLook.luminance(0xffffff) - 1) < 1e-9)
        #expect(CustomLook.luminance(0x7a7a7a) < 0.2)  // 0.198
        #expect(CustomLook.autoText(on: 0x7a7a7a) == 0xe2e2e2)
        #expect(CustomLook.luminance(0x7c7c7c) > 0.2)  // 0.205
        #expect(CustomLook.autoText(on: 0x7c7c7c) == 0x202020)
    }

    @Test func theOldColorsAreAllThereInOrder() {
        #expect(CustomLook.oldWheels.map(\.color) == WheelColor.allCases)
        #expect(Set(CustomLook.oldWheels.map(\.top)).count == WheelColor.allCases.count)
    }

    @Test(arguments: CustomLook.oldWheels)
    func aPersonWithAnOldColorSeesItUnchanged(old: CustomLook.OldWheel) {
        var body = CustomBody(old: old.color)
        #expect(body.shell == .invisible && body.text == nil)
        #expect(body.look == WheelLook(top: old.top, bottom: old.bottom, marks: old.marks, flush: false))
        // A turn of the Color bar and back gives the exact old wheel again. Silver has a strength
        // under 15 and Black has no strength and little brightness, so those two get stronger.
        let back = CustomBody(wheel: body.wheel.turned(.color, by: 5).turned(.color, by: -5))
        #expect((back.look == body.look) == (old.color != .silver && old.color != .black))
        // On metal the wheel is flat; the old marks stay.
        body.shell = .silver
        #expect(body.look == WheelLook(top: old.top, bottom: old.top, marks: old.marks, flush: true))
    }

    /// CLA-448: the nine ready colors, with the spec's bottoms and Auto marks on both kinds of shell.
    @Test func theReadyColorsAreTheSpecs() {
        let spec: [(String, UInt32, UInt32, UInt32, UInt32, UInt32)] = [
            ("White", 0xffffff, 0xdbdbdb, 0x424242, 0xffffff, 0x8d939a), ("Silver", 0xbabec1, 0xaeb2b4, 0x3a4047, 0xbabec1, 0x3a4047),
            ("Black", 0x242424, 0x181818, 0x999999, 0x202123, 0xededed), ("Midnight", 0x252d34, 0x21272e, 0x9aa3ad, 0x252d34, 0x9aa3ad),
            ("Deep Blue", 0x363b4f, 0x2e3345, 0xa3a9bb, 0x363b4f, 0xa3a9bb), ("Burgundy", 0x521a23, 0x48161f, 0xb99aa0, 0x521a23, 0xb99aa0),
            ("Dark Red", 0x7c1211, 0x6d0609, 0xcdb8b6, 0x7c1211, 0xcdb8b6), ("Red", 0xa11d1a, 0x820d0e, 0xf3e4e2, 0xa11d1a, 0xf3e4e2),
            ("Cosmic Orange", 0xa75a26, 0x98501f, 0xf6ece4, 0xa75a26, 0xf6ece4),
        ]
        #expect(CustomLook.readyWheels.map(\.name) == spec.map(\.0))
        for (place, (name, top, bottom, marks, metal, metalMarks)) in spec.enumerated() {
            for shell in BodyShell.allCases {
                var body = CustomBody(shell: shell)
                body.pickReady(place)
                #expect(body.look == (shell == .invisible || shell == .white ? WheelLook(top: top, bottom: bottom, marks: marks, flush: false)
                                        : WheelLook(top: metal, bottom: metal, marks: metalMarks, flush: true)), "\(name) \(shell)")
                #expect(body.readyPlace == place && body.wheel.code == CustomLook.readyWheels[place].code(on: shell))
            }
        }
        // Every old color is one of them, and a saved #242424 in a metal shell counts as Black, unchanged.
        #expect(CustomLook.oldWheels.allSatisfy { CustomBody(old: $0.color).readyPlace != nil })
        let saved = CustomBody(shell: .silver, wheel: BodyColor(code: 0x242424))
        #expect(saved.readyPlace == 2 && saved.look == WheelLook(top: 0x242424, bottom: 0x242424, marks: 0x999999, flush: true))
        #expect(CustomBody(wheel: BodyColor(hue: 4, strength: 84, brightness: 64)).readyPlace == nil)
    }

    /// No wheel step from a round place lands on an old color by chance.
    @Test func theStepsNeverMeetAnOldColor() {
        let old = Set(CustomLook.oldWheels.map(\.top))
        var met = 0
        for hue in 0..<48 { for strength in 0...25 { for brightness in 0...25 {
            let c = color(Double(hue) * 7.5, Double(strength) * 4, Double(brightness) * 4)
            if old.contains(c.code) { met += 1 }
        } } }
        #expect(met == 0)
    }

    @Test func thePersonsTextColorWinsAndCustomStartsFromAuto() {
        var body = CustomBody(old: .cosmicOrange)
        #expect(body.shownText.code == 0xf6ece4)
        let shown = body.look
        body.text = body.shownText  // Wheel Text goes from Auto to Custom: the device does not change
        #expect(body.look == shown)
        body.text = color(120, 100, 100)
        #expect(body.look.marks == 0x00ff00 && body.shownText == color(120, 100, 100))
        #expect(body.look.top == shown.top && body.look.bottom == shown.bottom)
    }
}
