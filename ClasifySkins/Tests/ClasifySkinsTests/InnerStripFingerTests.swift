import ClasifyCore
import CoreGraphics
import Testing

@testable import ClasifySkins

/// Plan part 10: the finger on the closed album strip, in design points.
@Suite struct InnerStripFingerTests {
    let duo = InnerLayout(width: 951, height: 669)
    let side = InnerLayout(width: 956, height: 440)




    /// #1248: the strip moves from the first point, and the cover under the finger moves with it.

    /// Codex on #1250: under Reduce Motion the store's place is not the one shown; each travel
    /// carries the gap, so the store's drag starts from the place shown.

    /// #1248 (CTO condition b): a tap that moved under 8 points puts the strip back where it was.

}
