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
    /// The card's background, #1c1c1c (spec); the system rounds the corners.
    static let background = Color(red: 0x1c / 255, green: 0x1c / 255, blue: 0x1c / 255)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LockActivityAttributes.self) { context in
            LockCard.live(context.state)
                .activityBackgroundTint(Self.background)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            // A plain view for now, the cover only (spec): the designed Island is a later feature.
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LockIslandCover(content: context.state, sharpCover: LockCoverFile.image(for: context.state)).frame(width: 44, height: 44)
                }
            } compactLeading: {
                LockIslandCover(content: context.state, sharpCover: LockCoverFile.image(for: context.state)).frame(width: 22, height: 22)
            } compactTrailing: {
                EmptyView()
            } minimal: {
                LockIslandCover(content: context.state, sharpCover: LockCoverFile.image(for: context.state)).frame(width: 22, height: 22)
            }
        }
    }
}
