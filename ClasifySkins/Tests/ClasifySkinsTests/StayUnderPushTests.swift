import AppKit
@testable import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-425, the second place: the main menu's covers must stay beside the list box until a push to a full
/// screen has ended (`PocketScreen.stay`). Its removal has the same form as the one that dropped the
/// old cover on the main menu (`MainArt.crossfade`), so this reads a real window while a push has only begun.
@MainActor @Suite(.serialized, .windowTurn) struct StayUnderPushTests {
    final class Model: ObservableObject {
        @Published var state: AppState
        init(_ state: AppState) { self.state = state }
    }

    static let size = CGSize(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight)

    /// The main menu with one cover beside it.
    static func menu() -> AppState {
        var s = PocketSnapshotTests().phoneLibrary()
        s.setupDone = true
        s.current = nil; s.isPlaying = false
        s.stack = [Frame(screen: .main)]
        s.mainArt = [ClasifyCore.Track(id: "a", title: "Song", artist: "Artist", duration: 200, coverID: "s", largeCoverID: "L")]
        return s
    }

    /// A push over ten hours: all reads come at its start, where the covers are in full view.
    static let pushTime = 36_000.0

    struct Scene: View {
        @ObservedObject var model: Model
        let driver: MoveDriver?, image: CGImage

        var measures: PocketMeasures {
            var m = PocketMeasures.phone
            m.push = PushTiming(time: StayUnderPushTests.pushTime, curve: PushTiming.phone.curve)
            return m
        }

        var body: some View {
            let image = image
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, measures)
                .environment(\.moveDriver, driver)
                .environment(\.reduceMotionOverride, false)
                .environment(\.artwork, Artwork({ _ in image }))
                .frame(width: StayUnderPushTests.size.width, height: StayUnderPushTests.size.height, alignment: .topLeading)
                .clipped()
        }
    }

    /// The covers' pixels right of the list box and its shadow, and the list box's pixels under the title.
    static func read(_ window: NSWindow) throws -> (covers: [UInt8], box: [UInt8]) {
        let image = try #require(CoverEdgeTests.windowImage(window), "no window picture")
        let k = Double(image.width) / StayUnderPushTests.size.width
        func bytes(_ x: Double, _ width: Double) throws -> [UInt8] {
            let cut = try #require(image.cropping(to: CGRect(x: x * k, y: 30 * k, width: width * k, height: 240 * k).integral))
            return try #require(K3DRimTests.rgba(cut, cut.width, cut.height))
        }
        return (try bytes(172, 122), try bytes(4, 140))
    }

    /// `clock`: the iPhone's way, with the move clock; without it, the Mac's way.
    @Test(arguments: [true, false])
    func theCoversStayWhileAPushBegins(clock: Bool) async throws {
        let image = try #require(PocketSnapshotTests.solidImage(red: 1, green: 1, blue: 0))
        let menu = Self.menu()
        let model = Model(menu), driver = clock ? MoveDriver() : nil
        let window = TestWindow.open(size: StayUnderPushTests.size, Scene(model: model, driver: driver, image: image))
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(0.6)
        let start = try Self.read(window)

        model.state = ReduceMotionOffMoveTests.go(menu, to: [.main, .settings])
        var line: [String] = [], worst = 0
        let from = CACurrentMediaTime()
        while CACurrentMediaTime() - from < 0.8 {
            driver?.tick(at: CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 60)
            let now = try Self.read(window)
            let covers = PixelDiff.worst(now.covers, start.covers)
            worst = max(worst, covers)
            line.append(String(format: "%.2f:", CACurrentMediaTime() - from) + "\(covers):\(PixelDiff.worst(now.box, start.box))")
        }
        print("CLA-425 stay under a push, clock \(clock), system Reduce Motion "
            + "\(ReduceMotionOffMoveTests.systemReduceMotion.map(String.init) ?? "-"), the views got false; s:covers:box " + line.joined(separator: " "))
        #expect(worst <= 12, "the covers changed by \(worst) while the push had only begun")

        // The control: the screen with no covers is seen.
        let settings = Model(ReduceMotionOffMoveTests.go(menu, to: [.main, .settings]))
        let without = TestWindow.open(size: Self.size, Scene(model: settings, driver: nil, image: image))
        defer { without.orderOut(nil); without.close() }
        try await BrightnessFadeTests.wait(0.6)
        #expect(PixelDiff.worst(try Self.read(without).covers, start.covers) > 40, "the reads do not see missing covers")
    }
}
