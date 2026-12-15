import ClasifyCore
import Testing

@testable import ClasifySkins

/// CLA-336 (Jason 15:24 JST 12-15, build 96: "clicking on Cover Flow triggers two taps?"): one
/// click for one album passed. A Cover Flow tap clicks in the skin (`PocketSkin.clicks`), and a
/// step that moves the middle cover clicks in the store (`Store.onFlowTick`, when `sel` changes
/// on Cover Flow). His recording: every tap on a side cover gave two clicks, 45-75 ms apart.
extension PocketSnapshotTests {
    /// The clicks one finger tap makes, as the phone runs it: the drag's down and lift (no move),
    /// then the tap: the skin's click, and the store's click when the middle cover moved.
    func clicksOfTap(on index: Int, _ s: inout AppState) -> Int {
        flow(&s, .flowDrag(travel: 0), .flowLift(velocity: 0))
        let before = s
        let tap = Action.flowTap(index: index)
        let skin = PocketSkin.clicks(tap) ? 1 : 0
        flow(&s, tap)
        let moved = before.top.screen == .coverFlow && s.top.screen == .coverFlow
            && before.stack.count == s.stack.count && before.top.sel != s.top.sel
        return skin + (moved ? 1 : 0)
    }

    @Test func aTapOnASideCoverClicksOnce() {
        var (s, _) = swipeLibrary()
        #expect(s.top.sel == 5)
        #expect(clicksOfTap(on: 6, &s) == 1)
        #expect(s.top.sel == 6)
    }

    /// The middle cover opens the song panel: one click, as a press.
    @Test func aTapOnTheMiddleCoverClicksOnceAsAPress() {
        var (s, _) = swipeLibrary()
        #expect(clicksOfTap(on: 5, &s) == 1)
        guard case .albumPanel = s.top.screen else { Issue.record("the middle tap opens the panel"); return }
    }
}
