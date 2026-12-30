import Foundation
import Testing

@testable import ClasifySkins

/// CLA-138 (build 330: at Cmd up from a big angle the device jumped about 25° toward the front
/// in one frame): `K3DFlipView`'s timeline must already run while the device is held, so the
/// turn that starts at the release draws its first frames with no wait.
@MainActor struct K3DReleaseTimelineTests {
    let t0 = Date(timeIntervalSinceReferenceDate: 1000)

    /// Held by a Cmd turn or an About drag: the timeline is not paused, at any time.

    /// The release's turn runs the timeline until it ends; at rest on the front it pauses again.

    /// The release's first frames move as the turn's clock says: at 60 fps the first frame is at
    /// most 4.5° from the held pose, from 45° and the full tilt. Build 330 showed about 25°.
}
