import Testing

@testable import ClasifySkins

/// CLA-299 (study of fix-series run 4: two shadows from launch until the first window resize):
/// exactly one of the 2D device and the Metal view draws the device's drop shadow, in every state.
struct K3DShadowSourceTests {
    /// Each state of the study's table: (name, ready, stand-in, renderer, source).
    static let states: [(String, Bool, Bool, Bool, K3DShadowSource)] = [
        // Launch, and a first frame's report that comes late or only at a resize: the 2D device.
        ("launch, no report yet", false, false, true, .flat),
        // The report came: the Metal view, at rest too.
        ("ready", true, false, true, .metal),
        // A Body pick before the report: the stand-in hides the 2D device and its shadow.
        ("Body pick before ready, stand-in", false, true, true, .metal),
        // The stand-in goes while the report still waits: back to the 2D device.
        ("stand-in ends before ready", false, false, true, .flat),
        ("Body pick after ready, stand-in", true, true, true, .metal),
        // A Color pick before the report: the 2D device stays opaque (`K3DHandover.shown`).
        ("Color pick before ready", false, false, true, .flat),
        // No Metal device: no renderer, no report, no Metal view to draw a shadow.
        ("no Metal", false, false, false, .flat),
        ("no Metal, stand-in", false, true, false, .flat),
        // The arrival before the report: nothing shows; the shadow is the hidden 2D device's.
        ("arrival hidden", false, false, true, .flat),
    ]

    @Test(arguments: states.indices) func oneSourceForEachState(_ i: Int) {
        let (name, ready, standIn, canDraw, source) = Self.states[i]
        #expect(K3DShadowSource.pick(ready: ready, standIn: standIn, canDraw: canDraw) == source, "\(name)")
    }

    /// The Metal view's shadow before the report is the run 4 fault: two shadows at rest.
    @Test func noMetalShadowAtRestBeforeTheReport() {
        #expect(K3DShadowSource.pick(ready: false, standIn: false, canDraw: true) == .flat)
    }
}
