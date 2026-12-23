import CoreGraphics
import Foundation
import Testing

@testable import ClasifySkins

/// CLA-402: the states' cover shadow is CSS's `box-shadow: 0 26px 60px rgba(0,0,0,.46)`: the shape
/// blurred by a Gaussian of sigma 30. Its share of black at two places, against the formula.
@Suite @MainActor struct InnerCoverShadowTests {
    /// The alpha byte at picture point (x, y).
    func alpha(_ image: CGImage, _ x: Int, _ y: Int) throws -> Int {
        let data = try #require(image.dataProvider?.data as Data?)
        return Int(data[y * image.bytesPerRow + x * 4 + 3])
    }

    @Test func theStatesShadowIsTheMocksBoxShadow() throws {
        let side: CGFloat = 340, pad = Int(InnerCoverShadow.pad)
        let image = try #require(InnerCoverShadow.css(width: side, height: side, down: 26, blur: 60, alpha: 0.46))
        #expect(image.width == 340 + 2 * pad && image.height == 340 + 2 * pad)
        // 6 under the cover, in the middle: 20 inside the shadow's lower edge, so .46 x 0.7475.
        let below = try alpha(image, pad + 170, pad + 340 + 6)
        #expect(abs(below - Int((0.46 * 0.7475 * 255).rounded())) <= 1, "below \(below)")
        // 6 right of the cover, half way down: .46 x 0.4207 (the mock reads 38 there over 46).
        let beside = try alpha(image, pad + 340 + 6, pad + 170)
        #expect(abs(beside - Int((0.46 * 0.4207 * 255).rounded())) <= 1, "beside \(beside)")
        // Far outside: none.
        #expect(try alpha(image, 2, 2) == 0)
        #expect(abs(InnerCoverShadow.cssCover(0, from: -1e9, to: 0, blur: 60) - 0.5) < 1e-12)
    }
}
