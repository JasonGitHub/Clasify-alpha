import Testing
@testable import ClasifyCore

/// Debt clean-up B: one place for the display size bounds. These pin the bounds that
/// `SidewaysMask`, `PhoneScreen.turning`, `sent`, the fold cover and `InnerTurn` read, so the
/// move to `DisplayKind` changes no answer.
@Suite struct DisplayKindTests {
    @Test func theShortSideNamesTheDisplay() {
        #expect(DisplayKind(shortSide: 0) == .unknown)
        #expect(DisplayKind(shortSide: -1) == .unknown)
        #expect(DisplayKind(shortSide: .nan) == .unknown)
        for side in [1.0, 320, 375, 402, 440, 449.9] { #expect(DisplayKind(shortSide: side) == .phone, "\(side)") }
        for side in [450.0, 466, 599.9] { #expect(DisplayKind(shortSide: side) == .duoOuter, "\(side)") }
        for side in [600.0, 669, 743.9] { #expect(DisplayKind(shortSide: side) == .duoInner, "\(side)") }
        for side in [744.0, 820, 1024, .infinity] { #expect(DisplayKind(shortSide: side) == .iPad, "\(side)") }
    }

    @Test func theBoundsAreTheSizeConstants() {
        #expect(DisplayKind(shortSide: PhoneScreen.phoneMaxSide) == .duoOuter)
        #expect(DisplayKind(shortSide: PhoneScreen.innerMinSide) == .duoInner)
        #expect(DisplayKind(shortSide: PhoneScreen.iPadMinSide) == .iPad)
        #expect(PhoneScreen.phoneMaxSide == 450 && PhoneScreen.innerMinSide == 600 && PhoneScreen.iPadMinSide == 744)
    }

    /// The old range checks, written out, give the same answers as the kind at every bound.
    @Test func theOldRangeChecksAgreeEverywhere() {
        let sides: [Double] = [-1, 0, 0.5, 375, 440, 449.9, 450, 466, 599.9, 600, 669, 743.9, 744, 1024, .nan]
        for side in sides {
            let kind = DisplayKind(shortSide: side)
            #expect((side > 0 && (side < 450 || side >= 600)) == kind.turns, "\(side)")
            #expect((side >= 450 && side < 600) == (kind == .duoOuter), "\(side)")
            #expect((side >= 600 && side < 744) == (kind == .duoInner), "\(side)")
            for allowed in [false, true] {
                #expect(SidewaysMask.allows(allowed, displayShortSide: side) == (allowed && side > 0 && (side < 450 || side >= 600)))
            }
        }
    }
}
