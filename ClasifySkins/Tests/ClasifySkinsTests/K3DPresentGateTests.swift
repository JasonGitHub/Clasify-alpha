import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-299 (frame test on #875: the main thread 0.86 s in `currentDrawable` as a Body spin
/// started): while a presented frame waits for its transaction's commit, a draw of the same kind
/// takes no drawable and is drawn after the commit. A hand-over frame is always drawn, and the
/// gate never stays shut.
struct K3DPresentGateTests {
    @Test func aDrawAfterTheCommitTakesADrawable() {
        var gate = K3DPresentGate()
        let r1 = gate.mayDraw(handover: false)
        #expect(r1)
        let first = gate.presented()
        let r2 = gate.committed(first)
        #expect(!r2)  // nothing was skipped
        #expect(gate.pending == nil)
        let r3 = gate.mayDraw(handover: false)
        #expect(r3)
    }

    @Test func aSecondDrawInTheSameTransactionWaitsForTheCommit() {
        var gate = K3DPresentGate()
        let first = gate.presented()
        let r4 = gate.mayDraw(handover: false)
        #expect(!r4)
        #expect(gate.redraw)
        let r5 = gate.committed(first)
        #expect(r5)  // the skipped frame is drawn now
        #expect(!gate.redraw && gate.pending == nil)
        let r6 = gate.mayDraw(handover: false)
        #expect(r6)
    }

    @Test func aHandOverFrameIsAlwaysDrawn() {
        var gate = K3DPresentGate()
        _ = gate.presented()
        let r7 = gate.mayDraw(handover: true)
        #expect(r7)
        #expect(!gate.redraw)
    }

    /// Fix-series run 6 (TURN_LATE at switch 9): the first frame that leaves angle 0 was
    /// skipped, and the turn showed first at 26.5 degrees. A spin-start frame is drawn while one
    /// present waits (it takes the second of 3 drawables), and skipped only when two wait, so
    /// the old block on the third drawable cannot come back.
    @Test func aSpinStartIsDrawnWhileOnePresentWaits() {
        var gate = K3DPresentGate()
        _ = gate.presented()
        let r11 = gate.mayDraw(handover: false, spinStart: true)
        #expect(r11)
        #expect(!gate.redraw)
    }

    @Test func aSpinStartIsSkippedWhenTwoPresentsWait() {
        var gate = K3DPresentGate()
        _ = gate.presented()
        let second = gate.presented()
        #expect(gate.waiting == 2)
        let r12 = gate.mayDraw(handover: false, spinStart: true)
        #expect(!r12)
        #expect(gate.redraw)
        let r13 = gate.committed(second)
        #expect(r13)
        #expect(gate.waiting == 0)
    }

    @Test func anOldCommitDoesNotOpenALaterPresentsWait() {
        var gate = K3DPresentGate()
        let first = gate.presented()
        let second = gate.presented()  // a hand-over frame, drawn while the first waited
        let r8 = gate.committed(first)
        #expect(!r8)
        #expect(gate.pending == second)
        let r9 = gate.mayDraw(handover: false)
        #expect(!r9)
        let r10 = gate.committed(second)
        #expect(r10)
    }

    /// The commit may never be reported (the view left its window): the safety timer opens the
    /// gate, and the skipped frame is asked for.
    @MainActor @Test func theSafetyTimerOpensTheGate() async throws {
        let view = K3DLayerView()
        view.presentedInTransaction()
        #expect(view.presentGate.pending != nil)
        #expect(!view.mayTakeDrawable(handover: false))
        try await Task.sleep(for: .seconds(K3DPresentGate.safety + 0.15))
        #expect(view.presentGate.pending == nil)
        #expect(view.mayTakeDrawable(handover: false))
    }
}

/// CLA-299 step 2 (Codex on #875): with Reduce Motion on (no spin), a Silver/Black change
/// crossfades the 2D device in `ColorPick.colorFade`. The Metal shadow, the one shadow now, fades
/// with it instead of switching at once.
struct K3DShadowFadeTests {
    typealias Flip = K3DFlipView<EmptyView>

    @Test func withNoFadeTheShadowIsTheTarget() {
        #expect(Flip.shadowBlack(1, fade: nil, at: .now) == 1)
    }

    @Test func aColorChangeWithNoSpinFadesTheShadowWithTheDevice() {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        let fade = (from: 0.0, start: start)
        #expect(Flip.shadowBlack(1, fade: fade, at: start) == 0)  // still Silver's at the change
        let half = Flip.shadowBlack(1, fade: fade, at: start.addingTimeInterval(ColorPick.colorFade / 2))
        #expect(abs(half - 0.5) < 0.01)
        #expect(Flip.shadowBlack(1, fade: fade, at: start.addingTimeInterval(ColorPick.colorFade)) == 1)
        #expect(Flip.shadowBlack(1, fade: fade, at: start.addingTimeInterval(5)) == 1)
    }

    @Test func aChangeBackInAFadeGoesOnFromWhereItIs() {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        let now = start.addingTimeInterval(ColorPick.colorFade / 2)
        let shown = Flip.shadowBlack(1, fade: (from: 0, start: start), at: now)
        let back = (from: shown, start: now)
        #expect(abs(Flip.shadowBlack(0, fade: back, at: now) - shown) < 0.001)
        #expect(Flip.shadowBlack(0, fade: back, at: now.addingTimeInterval(ColorPick.colorFade)) == 0)
    }
}
