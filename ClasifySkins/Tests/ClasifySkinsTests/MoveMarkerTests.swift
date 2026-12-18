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

    @Test func aClearMarkerChangesNoPixel() throws {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        let plain = try pixels(s, marker: nil)
        let marked = try pixels(s, marker: { AnyView(Color.clear) })
        #expect(plain == marked)
    }

    /// The marker sits at the screen's top left, 1 x 1: a red one shows only there.
    @Test func theMarkerIsOnePointAtTheTopLeft() throws {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        let plain = try pixels(s, marker: nil)
        let red = try pixels(s, marker: { AnyView(Color.red) })
        #expect(plain.count == red.count)
        let changed = zip(plain, red).filter { $0 != $1 }.count
        #expect(changed > 0)
        #expect(changed <= 2 * 2 * 4 * 4)  // at most a few pixels at 2x around one point
    }
}
