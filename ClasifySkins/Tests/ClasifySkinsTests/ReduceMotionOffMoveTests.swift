import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-394 (proof first, no fix): on Jason's iPad, Reduce Motion was on when the app started and
/// was turned off while it ran. After that, whole-screen moves and the doors did not slide for the
/// rest of the session (screens at their end places, only an in-place fade), while the move lines
/// said "clocked yes". These tests draw the phone's `PocketScreen` in a real window with a move
/// clock, flip `accessibilityReduceMotion` from on to off on the live view, then push a whole
/// screen (the main menu, a half screen, to Settings, a full one) and read back where the
/// screen's move marker is drawn while the clock runs. A control does the same push with Reduce
/// Motion off from the start.
@MainActor @Suite(.serialized) struct ReduceMotionOffMoveTests {
    final class Model: ObservableObject {
        @Published var state: AppState
        @Published var reduceMotion: Bool
        init(state: AppState, reduceMotion: Bool) {
            self.state = state
            self.reduceMotion = reduceMotion
        }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let driver: MoveDriver
        var body: some View {
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, .phone)
                .environment(\.moveDriver, driver)
                .environment(\.moveMarker, { AnyView(Color(red: 1, green: 0, blue: 0)) })
                .environment(\.accessibilityReduceMotion, model.reduceMotion)
                .frame(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight, alignment: .topLeading)
                .clipped()
        }
    }

    static var size: CGSize { CGSize(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight) }

    static func main() -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        s.stack = [Frame(screen: .main)]
        return s
    }

    /// The push from the main menu (half) to Settings (full): a whole-screen move, as the reducer
    /// makes it (`Reducer` "whole": `wholeSeq`, `wholeCame`, `navMove`).
    static func pushed(_ s: AppState) -> AppState {
        var s = s
        s.stack.append(Frame(screen: .settings))
        s.navSeq += 1
        s.navForward = true
        s.wholeSeq += 1
        s.wholeCame = s.navSeq
        s.navMove = AppState.move(between: .main, and: .settings, whole: true)
        return s
    }

    /// The x of each move marker (a pure red pixel) in the window's picture, in points.
    static func markers(_ image: CGImage) -> [Double] {
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let ctx = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        ctx?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let scale = Double(width) / size.width
        var xs: Set<Int> = []
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                if bytes[i] > 200 && bytes[i + 1] < 60 && bytes[i + 2] < 60 { xs.insert(x) }
            }
        }
        return xs.sorted().map { Double($0) / scale }
    }

    struct Read {
        let elapsed: Double
        let markers: [Double]
    }

    /// Shows the main menu, flips Reduce Motion as asked, pushes Settings, then ticks the clock
    /// at about 60 Hz for 0.8 s and reads the window at each tick.
    static func run(reduceMotionAtStart: Bool) async throws -> [Read] {
        let driver = MoveDriver()
        let model = Model(state: main(), reduceMotion: reduceMotionAtStart)
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Scene(model: model, driver: driver))
        window.contentView?.wantsLayer = true
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(1.0)
        if reduceMotionAtStart {
            model.reduceMotion = false  // the setting goes off while the app runs
            try await BrightnessFadeTests.wait(0.5)
        }
        let start = CACurrentMediaTime()
        model.state = pushed(model.state)
        var reads: [Read] = []
        while CACurrentMediaTime() - start < 0.8 {
            driver.tick(at: CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 60)
            let image = try #require(CoverEdgeTests.windowImage(window), "no window picture")
            reads.append(Read(elapsed: CACurrentMediaTime() - start, markers: markers(image)))
        }
        return reads
    }

    /// A read part way: a marker drawn between the screen's left edge and the window's right edge
    /// (the new screen comes in from the right; at rest its marker is at the left).
    static func midway(_ reads: [Read]) -> Read? {
        reads.first { $0.markers.contains { $0 > 10 && $0 < size.width - 10 } }
    }

    static func describe(_ reads: [Read]) -> String {
        reads.map { String(format: "%.3f s: ", $0.elapsed) + ($0.markers.isEmpty ? "none" : $0.markers.map { String(format: "%.1f", $0) }.joined(separator: " ")) }
            .joined(separator: "; ")
    }

    /// Control: Reduce Motion off from the start. The whole-screen push is drawn part way.
    @Test func aWholePushSlidesWithReduceMotionOff() async throws {
        let reads = try await Self.run(reduceMotionAtStart: false)
        print("CLA-394 control: " + Self.describe(reads))
        #expect(Self.midway(reads) != nil, "no marker part way: \(Self.describe(reads))")
    }

    /// CLA-394: Reduce Motion on at start, then off on the live view. The next whole-screen push is
    /// drawn part way, as in the control.
    @Test func aWholePushSlidesAfterReduceMotionGoesOff() async throws {
        let reads = try await Self.run(reduceMotionAtStart: true)
        print("CLA-394 on then off: " + Self.describe(reads))
        #expect(Self.midway(reads) != nil, "no marker part way: \(Self.describe(reads))")
    }
}
