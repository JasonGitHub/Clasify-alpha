import ClasifyCore
import CoreGraphics
import Testing

@testable import ClasifySkins

/// The finger on the open album, as the mock's `page` (flow.js): a swipe to the left folds the
/// page back, 400 points for the whole fold; an upright move on the page is the list's scroll;
/// a tap beside the page closes.
struct InnerPageSwipeTests {
    let m = InnerMeasures.duo
    var onPage: CGPoint { CGPoint(x: m.spine + 200, y: m.pagesTop + 200) }
    var beside: CGPoint { CGPoint(x: 10, y: 20) }





}
