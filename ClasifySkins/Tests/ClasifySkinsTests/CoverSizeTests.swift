import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The phone draws the 300 unit screen scaled (`PhoneLook.scale`), so its covers take more
/// pixels than the Mac's. Covers follow their drawn pixels; the Mac keeps what it did.
@Suite @MainActor struct CoverSizeTests {
    /// A Pro Max: 440 x 0.889 / 300 points a unit, at 3 pixels a point.
    static let proMax = PocketMeasures(pointsPerUnit: 440 * PhoneLook.screenShare / 300)




    /// Build 13 (Jason 17:36 JST 12-12): Cover Flow's covers looked soft on a Pro Max. Its
    /// 144 unit cover is 563 px there, so it takes the large cover; the default one stands in
    /// while it loads. The Mac's 120 point cover at 2x is 240 px: the default one, as before.
    /// #828: Cover Flow's cover grew to 161.3 units on the phone, which is 631 px on a Pro Max,
    /// over the 600 px limit. Covers are still picked by the old 144 side (563 px), so the
    /// default cover still stands in there while the large one loads.



    /// Offline main menu (Jason 16:40 JST 12-18): the phone keeps on disk the cover that its
    /// main menu asks (`OfflineCovers.mainArtID` with no stand-in). This ties the two: on a Pro
    /// Max and an SE the default cover may not stand in there, and the panel asks that same ID.
    /// A later size change that lets it stand in fails here, so the disk fetch is looked at too.



}
