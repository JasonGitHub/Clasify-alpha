import ClasifyCore
import CoreGraphics
import SwiftUI
import Testing
@testable import ClasifySkins

/// Move-120 (log only): the phone's move marker rides inside the sliding screen and changes
/// nothing that shows. A clear marker gives the same pixels as none.
@Suite @MainActor struct MoveMarkerTests {
    func pixels(_ state: AppState, marker: (@MainActor @Sendable () -> AnyView)?) throws -> Data {
        let view = PocketScreen(state: state, bezel: false)
            .environment(\.pocketMeasures, .phone)
            .environment(\.animationTime, 1000)
            .environment(\.moveMarker, marker)
            .frame(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data as Data?)
    }


    /// The marker sits at the screen's top left, 1 x 1: a red one shows only there.
}
