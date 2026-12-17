import ActivityKit
import ClasifySkins
import SwiftUI
import WidgetKit

/// CLA-224: the "myPod Lock" extension. It only draws the lock screen card's Live Activity;
/// the app starts, updates and ends it. No home screen widgets.
@main
struct LockWidgets: WidgetBundle {
    var body: some Widget {
        LockActivityWidget()
    }
}

struct LockActivityWidget: Widget {
    /// The card's background, #1c1c1c (spec), and #101010 when the lock screen is dim
    /// (CLA-310); the system rounds the corners.
    static let background = Color(red: 0x1c / 255, green: 0x1c / 255, blue: 0x1c / 255)
    static let dimBackground = Color(red: 0x10 / 255, green: 0x10 / 255, blue: 0x10 / 255)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LockActivityAttributes.self) { context in
            LockCardActivity(content: context.state)
        } dynamicIsland: { context in
            // CLA-356: the compact and minimal items get one image of at most 66 pixels (22 points
            // at 3x), read once for both; with the 252 pixel file iOS showed a grey square.
            let small = LockIslandCover.islandImage(for: context.state, in: LockCoverFile.folder())
            // A plain view for now, the cover only (spec): the designed Island is a later feature.
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LockIslandCover(content: context.state, sharpCover: LockCoverFile.image(for: context.state)).frame(width: 44, height: 44)
                }
            } compactLeading: {
                LockIslandCover(content: context.state, image: small).frame(width: 22, height: 22)
            } compactTrailing: {
                EmptyView()
            } minimal: {
                LockIslandCover(content: context.state, image: small).frame(width: 22, height: 22)
            }
        }
        // CLA-339 / CLA-351: the watch's Smart Stack (watchOS 11) gets its own small card. CarPlay
        // (iOS 26) takes `.small` too.
        .supplementalActivityFamilies([.small])
    }
}

/// The card, with the activity's background in the card body's color, On or Off (CLA-310).
struct LockCardActivity: View {
    let content: LockCardContent
    @Environment(\.isLuminanceReduced) private var off

    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small:
            // CLA-351: the plain dark watch card fills the view with its own gradient; the tint
            // is the gradient's bottom, for a system platter behind it. No buttons: a tap does
            // what the system does for any Live Activity. CarPlay's `.small` gets the same card.
            LockWatchCard(content: content)
                .activityBackgroundTint(LockWatchCard.tint(off: off))
                .activitySystemActionForegroundColor(.white)
        default:
            card
        }
    }

    private var card: some View {
        LockCard.live(content)
            .activityBackgroundTint(off ? LockActivityWidget.dimBackground : LockActivityWidget.background)
            .activitySystemActionForegroundColor(.white)
    }
}
