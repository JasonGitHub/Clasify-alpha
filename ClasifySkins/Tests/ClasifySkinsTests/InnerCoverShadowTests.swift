import AppKit
import CoreGraphics
import SwiftUI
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


    /// The no-albums cover alone on the mock's background gray (#2d343c): its shadow shows beside it
    /// and under it, saved as `duo-inner-state-cover-alone.png`.
}
