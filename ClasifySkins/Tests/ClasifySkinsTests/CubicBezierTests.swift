import Testing

@testable import ClasifySkins

/// The one `CubicBezier` in place of four copies: each caller gives the value that its own copy gave,
/// to the last bit.
@MainActor @Suite struct CubicBezierTests {
    @Test func eachCallerGivesTheValueOfItsOldCopy() {
        #expect(ClickWheel.LabelGlow.easeInOut(0.3) == 0.18739590661811023)
        #expect(ColorPick.bezier(0.3, 0.25, 0.1, 0.25, 1) == 0.5133151609730188)
        #expect(PocketAbout.bezier(0.25, 0.1, 0.25, 1, 0.3) == 0.5133151610464304)
        #expect(PushTiming.mac.progress(at: 0.066) == 0.7472728856193753)
    }

    @Test func outsideItsEndsItStaysAtThem() {
        let curve = CubicBezier(0.25, 0.1, 0.25, 1)
        #expect(curve.y(at: -1) == 0 && curve.y(at: 0) == 0 && curve.y(at: 1) == 1 && curve.y(at: 2) == 1)
    }
}
