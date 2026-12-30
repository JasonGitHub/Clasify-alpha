import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The bottom bar with a progress line on a phone on its side (sideways spec, "Bottom bar with a
/// progress line"; Jason's BUILD OK 15:54 JST 12-23). Numbers are the spec's, in design points of
/// the 956 x 440 layout. MATCH pictures go to `SNAPSHOT_DIR/duo-inner-bar/side-line-*` at 1x and 3x.
@Suite @MainActor struct InnerLineBarSnapshotTests {
    let bar = InnerBarSnapshotTests()
    var shots: InnerAlbumScreenSnapshotTests { bar.shots }
    static let size = InnerAlbumScreenSnapshotTests.side, se = CGSize(width: 667, height: 375)
    // Spec: bar 600 x 56 at x 178, y 354; cover 38 at x 188; line x 238, 372 wide, y 362, 20 high;
    // progress row x 238, 374 wide, y 386, 16 high; keys 44 at x 628, 676, 724, y 360.
    static let mid = 382.0, cover = 188.0 + 19, words = 238.0, lineEnd = 610.0
    static let rowMid = 394.0, rowLeft = 238.0, rowRight = 612.0
    static let keys = [650.0, 698, 746]

    /// The line's ends: after the time played and 8, to 8 before the time left.
    func line(_ played: String, _ left: String) -> (from: Double, to: Double) {
        let p = InnerSongLine.textWidth(played, size: 12, weight: .medium), l = InnerSongLine.textWidth(left, size: 12, weight: .medium)
        return (Self.rowLeft + p + 8, Self.rowRight - l - 8)
    }

    func gray(_ b: NSBitmapImageRep, _ x: Double, _ y: Double) -> Int { bar.gray(bar.rgb(b, x, y)) }







}
