import AppKit
import ClasifyCore
import Combine
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-366 (Jason "Sure" 18:28 JST 12-17): on the Brightness screen the change between two steps
/// is a short fade (0.15 s, linear), not a jump: the dim over the drawn screen and the bar's fill.
/// Elsewhere (a screen slide, launch with a saved level) the dim shows at once, as before.
///
/// `ImageRenderer` draws only the end of an animation, so these tests draw in a real window and
/// read back what Core Animation shows on screen (`CoverEdgeTests.shown`'s way), part way through.
@MainActor struct BrightnessFadeTests {
    /// What the window shows; the test changes it while the window is up.
    final class Model: ObservableObject {
        @Published var dim = 1.0
        @Published var level = 100
        var fades = true
    }

    struct Scene: View {
        @ObservedObject var model: Model
        var body: some View {
            ZStack(alignment: .topLeading) {
                Color.white
                PocketBrightness(level: model.level).frame(width: 300, height: 120)
            }
            .overlay { ScreenDim(dim: model.dim, fades: model.fades) }
        }
    }

    static let size = CGSize(width: 300, height: 160)

    /// Waits on the main actor without holding it. A nested `RunLoop.main.run` inside the test
    /// (a main-queue job) does not run SwiftUI's animation updates: on run 50028017237 nothing
    /// moved in 0.46 s, while a change with no animation showed at once.
    static func wait(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
    /// `AppState.screenDim` at brightness 0.
    static let lowest: Double = {
        var s = AppState()
        s.brightness = 0
        return s.screenDim
    }()

    /// Shows the scene, changes it at once from full to `level` 0 (dim 0.40), waits `after`
    /// seconds and reads the window: the grey of the white ground, and the bar's fill length.
    static func read(fades: Bool, after: Double) async throws -> (ground: Double, fill: Int) {
        let model = Model()
        model.fades = fades
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Scene(model: model).frame(width: size.width, height: size.height))
        window.orderFrontRegardless()
        try await BrightnessFadeTests.wait(1.0)
        defer { window.orderOut(nil); window.close() }
        model.level = 0
        model.dim = Self.lowest
        try await BrightnessFadeTests.wait(after)
        let image = try #require(CoverEdgeTests.windowImage(window))
        let g = CoverEdgeTests.Grey(image)
        let scale = Double(image.width) / size.width
        // The white ground at the bottom left, under the bar's row.
        let ground = g[Int(10 * scale), Int(150 * scale)]
        // The bar: the row (13.2 sun, 10, 196 bar, 10, 19.2 sun = 248.4) centered in 300, so the
        // bar runs from x 49 to 245; the row's middle is 5 above the 120 high frame's (padding 10).
        // Its fill is darker (blue) than the track; count the dark columns.
        let y = Int(55 * scale), left = Int(50 * scale), right = Int(244 * scale)
        var fill = 0
        for x in left..<right where g[x, y] < 0.85 * ground { fill += 1 }
        return (ground, Int(Double(fill) / scale))
    }

    /// The fade tests stretch the fade to this length, so a slow runner still reads it under way
    /// (on 9cdffc7 a 0.06 s wait came back after the 0.15 s fade had ended). No test sets it back:
    /// only these fade tests draw a fading dim.
    static let testFadeLength = 2.0

    @Test func theShippedFadeIsAHundredFiftyMilliseconds() {
        #expect(ScreenDim.shippedFadeLength == 0.15)
    }

    /// Part way through the fade, the ground is between full and the new dim, and so is the bar.
    /// If the picture is already at its end value here, the fade does not run in the window.
    @Test func theDimAndTheBarFadeOnTheBrightnessScreen() async throws {
        ScreenDim.fadeLength = Self.testFadeLength
        let mid = try await Self.read(fades: true, after: 0.5)
        let low = 255 * Self.lowest
        #expect(mid.ground > low + 15 && mid.ground < 255 - 15, "ground \(mid.ground) mid-fade, ends 255 and \(low)")
        #expect(mid.fill > 20 && mid.fill < 180, "bar fill \(mid.fill) of 196 mid-fade")
        let end = try await Self.read(fades: true, after: Self.testFadeLength + 1)
        #expect(abs(end.ground - low) <= 3, "ground \(end.ground) after the fade, want \(low)")
        #expect(end.fill <= 2, "bar fill \(end.fill) after the fade")
    }

    /// Without the fade (any other change of the dim), the new dim shows at once.
    @Test func elsewhereTheDimShowsAtOnce() async throws {
        let at = try await Self.read(fades: false, after: 0.06)
        let low = 255 * Self.lowest
        #expect(abs(at.ground - low) <= 3, "ground \(at.ground) right after the change, want \(low)")
    }

    /// At full the overlay draws nothing that shows: pixel for pixel the screen without it.
    @Test func atFullTheOverlayShowsNothing() throws {
        let sample = Color(red: 0.3, green: 0.6, blue: 0.9).frame(width: 40, height: 40)
        func render(_ overlay: Bool) throws -> Data? {
            let r = ImageRenderer(content: sample.overlay { if overlay { ScreenDim(dim: 1, fades: false) } })
            r.scale = 2
            return NSBitmapImageRep(cgImage: try #require(r.cgImage)).representation(using: .png, properties: [:])
        }
        #expect(try render(true) == render(false))
    }
}

/// CLA-366 on the whole phone: the Brightness screen in `PocketSkin`, in a real window, from full
/// to 0 in one step. Real-size (1x on CI) pictures for the look check go to `SNAPSHOT_DIR` as
/// `phone-pro-max-cla366-<before|mid|after>.png`.
extension PocketSnapshotTests {
    final class FadeModel: ObservableObject {
        @Published var state: AppState
        init(_ state: AppState) { self.state = state }
    }

    struct FadeScene: View {
        @ObservedObject var model: FadeModel
        let phone: Phone
        var body: some View {
            PocketSkin(state: model.state, interactive: false, phone: true)
                .environment(\.phoneSafeArea, phone.safe)
                .frame(width: phone.size.width, height: phone.size.height)
        }
    }

    @Test func thePhonesBrightnessScreenFades() async throws {
        let phone = Self.phones[2]
        var s = phoneLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .brightness)]
        let model = FadeModel(s)
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: phone.size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: FadeScene(model: model, phone: phone))
        window.orderFrontRegardless()
        try await BrightnessFadeTests.wait(1.0)
        defer { window.orderOut(nil); window.close() }
        func shot(_ name: String) throws -> CoverEdgeTests.Grey {
            let image = try #require(CoverEdgeTests.windowImage(window), "\(name): no window picture")
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
               let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-pro-max-cla366-\(name).png"))
            }
            return CoverEdgeTests.Grey(image)
        }
        let before = try shot("before")
        ScreenDim.fadeLength = BrightnessFadeTests.testFadeLength
        model.state.brightness = 0
        try await BrightnessFadeTests.wait(0.5)
        let mid = try shot("mid")
        try await BrightnessFadeTests.wait(BrightnessFadeTests.testFadeLength + 0.5)
        let after = try shot("after")
        // A point on the screen's glass, under the bar's row.
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let scale = Double(before.width) / phone.size.width
        let x = Int(look.screen.midX * scale), y = Int((look.screen.minY + look.screen.height * 0.85) * scale)
        let full = before[x, y]
        #expect(full > 150, "the glass at full: \(full)")
        #expect(abs(after[x, y] - full * BrightnessFadeTests.lowest) <= 4, "after: \(after[x, y]), want \(full * BrightnessFadeTests.lowest)")
        let part = mid[x, y] / full
        #expect(part > BrightnessFadeTests.lowest + 0.06 && part < 0.94, "mid-fade: \(part) of full")
    }
}
