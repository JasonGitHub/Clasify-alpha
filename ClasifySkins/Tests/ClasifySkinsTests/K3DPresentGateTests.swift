import Foundation
import Testing

@testable import ClasifySkins

/// CLA-299 (frame test on #875: the main thread 0.86 s in `currentDrawable` as a Body spin
/// started): while a presented frame waits for its transaction's commit, a draw of the same kind
/// takes no drawable and is drawn after the commit. A hand-over frame is always drawn, and the
/// gate never stays shut.
struct K3DPresentGateTests {
    @Test func aDrawAfterTheCommitTakesADrawable() {
        var gate = K3DPresentGate()
        #expect(gate.mayDraw(handover: false))
        let first = gate.presented()
        #expect(!gate.committed(first))  // nothing was skipped
        #expect(gate.pending == nil)
        #expect(gate.mayDraw(handover: false))
    }

    @Test func aSecondDrawInTheSameTransactionWaitsForTheCommit() {
        var gate = K3DPresentGate()
        let first = gate.presented()
        #expect(!gate.mayDraw(handover: false))
        #expect(gate.redraw)
        #expect(gate.committed(first))  // the skipped frame is drawn now
        #expect(!gate.redraw && gate.pending == nil)
        #expect(gate.mayDraw(handover: false))
    }

    @Test func aHandOverFrameIsAlwaysDrawn() {
        var gate = K3DPresentGate()
        _ = gate.presented()
        #expect(gate.mayDraw(handover: true))
        #expect(!gate.redraw)
    }

    @Test func anOldCommitDoesNotOpenALaterPresentsWait() {
        var gate = K3DPresentGate()
        let first = gate.presented()
        let second = gate.presented()  // a hand-over frame, drawn while the first waited
        #expect(!gate.committed(first))
        #expect(gate.pending == second)
        #expect(!gate.mayDraw(handover: false))
        #expect(gate.committed(second))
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
