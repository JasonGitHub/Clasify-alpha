import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-332 (Jason, build 94: "When I touch the side album it sometime jumps 2"): a tap on a side
/// cover takes the cover the finger sees. Side covers overlap; the one nearer the middle is drawn
/// on top, and its outer edge is drawn larger (the turn's near edge).
@Suite @MainActor struct CoverFlowTapTests {
    /// All phones use the phone measures; they differ only in points per unit (Pro Max, SE).
    static let phones = [440.0, 375.0].map { width -> PocketMeasures in
        var m = PocketMeasures.phone
        m.pointsPerUnit = width * PhoneLook.screenShare / 300
        return m
    }


    /// While the strip moves (a drag, a coast) its place is not whole: the covers are where they
    /// are drawn then.

    /// At the list's ends, a tap where no cover is takes none, never a place outside the list.
}
