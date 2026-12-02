import CoreGraphics
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-196: the test switch `nano.try`. Each color turns it on; any other value, or none, is off.
@Suite struct K3DTryTests {
    @Test(arguments: ["silver", "black", "pink", "blue", "green", "red"])
    func eachColorTurnsTheNanoOn(_ value: String) {
        let color = K3DTry.color(value)
        #expect(color?.rawValue == value)
        #expect(color.map { K3DBody.nano($0) } == K3DBody.nano(K3DBody.NanoColor(rawValue: value)!))
    }

    @Test(arguments: [nil, "", "Pink", " pink", "gold", "true", "1", "classic"] as [String?])
    func noValueOrAnyOtherValueIsOff(_ value: String?) {
        #expect(K3DTry.color(value) == nil)
    }

    /// Off on the test Mac: the renderer draws the classic, and the device's own color is used.
    @Test func offTheClassicAndItsOwnColor() {
        #expect(K3DTry.key == "nano.try")
        #expect(K3DTry.nano == nil && K3DTry.body == .classic)
        #expect(K3DTry.black(true) && !K3DTry.black(false))
    }

    /// The nano has no parts, so `K3DFlip.canOpen` is false with it on: no take-apart.
    @Test func theNanoCannotComeApart() {
        #expect(K3DBody.classic.hasParts)
        for color in K3DBody.NanoColor.allCases { #expect(!K3DBody.nano(color).hasParts) }
    }

    /// The 3D body's shadow comes from the drawn body: the nano's front is 22 pt wider and 95 pt
    /// shorter than the classic's, about the same center. The classic is as before.
    @Test @MainActor func theShadowOutlineFollowsTheBody() {
        func box(_ body: K3DBody) -> CGRect {
            K3DShadow.polygon(K3DShadow.outlineHull(angle: 0, lift: 0, drop: 0, body: body)).boundingRect
        }
        let classic = box(.classic), nano = box(.nano(.pink))
        #expect(classic == box(K3DTry.body))
        #expect(abs((nano.width - classic.width) - 22) < 3 && abs((classic.height - nano.height) - 95) < 6)
        #expect(abs(nano.midX - classic.midX) < 0.5 && abs(nano.midY - classic.midY) < 0.5)
    }
}
