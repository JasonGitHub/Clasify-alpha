import Testing

@testable import ClasifySkins

/// CLA-405: the frame test's line that says what the main thread did in a gap between two frames.
struct K3DMainPhasesTests {

    /// The part still running at the gap's end counts up to it, and a part before the gap does not.


    /// It never grows without end, and the newest parts stay.
}
