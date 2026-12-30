import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1256 (Jason's BUILD OK 00:31 JST 12-24, spec design-review/iphone-cx/sideways/drag-line.md):
/// dragging the bar's progress line, on a phone on its side and on the Duo. MATCH pictures:
/// `SNAPSHOT_DIR/duo-inner-bar/drag-*` (rest, held, after the lift, paused; side and Duo).
@Suite @MainActor struct InnerLineDragSkinTests {
    let bar = InnerBarSnapshotTests()
    static let side = InnerAlbumScreenSnapshotTests.side, duo = InnerAlbumScreenSnapshotTests.duo

    // MARK: the finger (CTO point a: nothing before 4 pt; a lift under 4 pt is the tap)





    // MARK: the look

    static func dragged(_ s: AppState, _ fraction: Double) -> AppState {
        var s = s
        _ = reduce(&s, .lineDrag(fraction: fraction), InnerBarSnapshotTests.at(200))
        return s
    }

    /// The row's middle in the window's design points, and its left and right.
    static func row(_ m: InnerMeasures) -> (mid: Double, left: Double, right: Double) {
        let left = m.barLeft + m.barWordsLeft, mid = m.barTop + m.barRowTop + 8
        return (mid, left, left + m.barRowWidth)
    }

    func gray(_ b: NSBitmapImageRep, _ x: Double, _ y: Double) -> Int { bar.gray(bar.rgb(b, x, y)) }


}
