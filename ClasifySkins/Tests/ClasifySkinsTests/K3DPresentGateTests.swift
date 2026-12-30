import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-299 (frame test on #875: the main thread 0.86 s in `currentDrawable` as a Body spin
/// started): while a presented frame waits for its transaction's commit, a draw of the same kind
/// takes no drawable and is drawn after the commit. A hand-over frame is always drawn, and the
/// gate never stays shut.
struct K3DPresentGateTests {



    /// Fix-series run 6 (TURN_LATE at switch 9): the first frame that leaves angle 0 was
    /// skipped, and the turn showed first at 26.5 degrees. A spin-start frame is drawn while one
    /// present waits (it takes the second of 3 drawables), and skipped only when two wait, so
    /// the old block on the third drawable cannot come back.



    /// The commit may never be reported (the view left its window): the safety timer opens the
    /// gate, and the skipped frame is asked for.
}

/// CLA-299 step 2 (Codex on #875): with Reduce Motion on (no spin), a Silver/Black change
/// crossfades the 2D device in `ColorPick.colorFade`. The Metal shadow, the one shadow now, fades
/// with it instead of switching at once.
struct K3DShadowFadeTests {
    typealias Flip = K3DFlipView<EmptyView>



}
