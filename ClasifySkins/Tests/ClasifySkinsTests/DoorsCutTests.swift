import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1459: Center on Cover Flow in the main menu, and a second Center 100 to 180 ms later. The doors
/// still open then. On the phone, the covers on the menu's right half slid left over the left half,
/// stayed there and were gone in one frame. The right door only moves right: its left edge is never
/// left of the middle of the screen. Each test reads where the window draws the menu's green cover.
@MainActor @Suite(.serialized, .windowTurn) struct DoorsCutTests {
    typealias Move = ReduceMotionOffMoveTests

    struct Scene: View {
        @ObservedObject var model: Move.Model
        let driver: MoveDriver
        let trace: MoveTraceSink
        let cover: CGImage
        var body: some View {
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, PocketMeasures.phone)
                .environment(\.moveDriver, driver)
                .environment(\.moveTrace, trace)
                .environment(\.artwork, Artwork { [cover] in $0 == "green" ? cover : nil })
                .environment(\.reduceMotionOverride, false)
                .frame(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight, alignment: .topLeading)
                .clipped()
        }
    }

    /// The sides that the clocked whole-screen moves drew, with the time since the first press.
    @MainActor final class Sides {
        var begun = CACurrentMediaTime(), lines: [String] = []
        func add(_ s: MoveSideSample) {
            guard !s.push else { return }
            lines.append("\(Int((CACurrentMediaTime() - begun) * 1000)):\(s.entering ? "in" : "out")\(s.seq)"
                         + String(format: " m%.2f s%.2f", s.moving, s.side))
        }
    }

    /// The middle of the screen: the menu cover's left edge at rest.
    static let middle = Double(Pocket.paneWidth)

    /// One window read: the seconds since the first press, and the green cover's left and right
    /// edges in points (nil: no green).
    struct Read { let time: Double, edges: ClosedRange<Double>? }

    static func green(_ image: CGImage) -> ClosedRange<Double>? {
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let ctx = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        ctx?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let row = height * 3 / 4  // under the gloss
        let xs = (0..<width).filter { x in
            let i = (row * width + x) * 4
            return Int(bytes[i + 1]) - Int(max(bytes[i], bytes[i + 2])) > 80
        }
        guard let first = xs.first, let last = xs.last else { return nil }
        let scale = Double(width) / Move.size.width
        return Double(first) / scale...Double(last + 1) / scale
    }

    /// The main menu, Center on Cover Flow, and `second` (the state after the second press) `after`
    /// seconds later. Reads the window for 1.2 s from the first press, on the real clock.
    static func open(_ name: String, after: Double = 0.13, second: ((AppState) -> AppState)?) async throws -> [Read] {
        let cover = try #require(PocketSnapshotTests.solidImage(red: 0, green: 1, blue: 0))
        var state = Move.at([.main])
        state.setupDone = true
        state.mainArt = [Track(id: "t", title: "T", artist: "A", duration: 100, coverID: "green")]
        let model = Move.Model(state: state, reduceMotion: false), driver = MoveDriver()
        let sides = Sides()
        let trace = MoveTraceSink(began: { _, _, _, _ in }, side: { sides.add($0) })
        let window = TestWindow.open(size: Move.size, Scene(model: model, driver: driver, trace: trace, cover: cover))
        defer { window.orderOut(nil); window.close() }
        for _ in 0..<40 {
            driver.tick(at: CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 60)
        }
        let rest = try #require(CoverEdgeTests.windowImage(window).flatMap(green), "\(name): no menu cover at rest")
        #expect(abs(rest.lowerBound - middle) < 2, "\(name): the menu cover rests at \(rest)")
        sides.lines = []
        let begun = CACurrentMediaTime()
        sides.begun = begun
        model.state = Move.go(model.state, to: [.main, .coverFlow])
        var reads: [Read] = [], images: [CGImage] = []
        var cut: Double? = second == nil ? 0 : nil
        while CACurrentMediaTime() - begun < 1.2 {
            if cut == nil, let second, CACurrentMediaTime() - begun >= after {
                cut = CACurrentMediaTime() - begun
                model.state = second(model.state)
            }
            driver.tick(at: CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 120)
            guard let image = CoverEdgeTests.windowImage(window) else { continue }
            reads.append(Read(time: CACurrentMediaTime() - begun, edges: green(image)))
            images.append(image)
        }
        for (read, image) in zip(reads, images) { save(image, name + String(format: "-%04d", Int(read.time * 1000))) }
        print("doors cut \(name): second press at \(Int((cut ?? 0) * 1000)) ms; ms:left-right of the menu cover: "
              + reads.map { r in "\(Int(r.time * 1000)):" + (r.edges.map { String(format: "%.0f-%.0f", $0.lowerBound, $0.upperBound) } ?? "-") }
                .joined(separator: " "))
        print("doors cut \(name) sides: " + sides.lines.joined(separator: " | "))
        return reads
    }

    static func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("doors-cut-\(name).png"))
    }

    /// The left edge farthest to the left: the middle of the screen when the door only moves right.
    static func farthest(_ reads: [Read]) -> Double { reads.compactMap { $0.edges?.lowerBound }.min() ?? middle }

    static func panel(_ s: AppState) -> AppState { Move.go(s, to: [.main, .coverFlow, .albumPanel(album: "a")]) }

    /// Control: one press. The right door moves right only.
    @Test func onePressOpensTheRightDoorToTheRight() async throws {
        let reads = try await Self.open("one", second: nil)
        #expect(Self.farthest(reads) > Self.middle - 2, "the menu cover went left to \(Self.farthest(reads))")
        #expect(reads.contains { ($0.edges?.lowerBound ?? 0) > Self.middle + 5 }, "no read shows the door part way")
    }

    /// The fault: a second Center while the doors open.
    @Test(arguments: [0.10, 0.13, 0.18]) func aSecondPressKeepsTheRightDoorOnItsSide(after: Double) async throws {
        let reads = try await Self.open("two-\(Int(after * 1000))", after: after, second: Self.panel)
        #expect(Self.farthest(reads) > Self.middle - 2, "the menu cover went left to \(Self.farthest(reads))")
    }

    /// The cause, one thing changed: the same second press, but the state still says `.doors`. The
    /// menu's copy leaves as in the fault; only the kind of move in the environment stays.
    @Test func theSamePressWithTheDoorsKindKept() async throws {
        let reads = try await Self.open("kept") { s in
            var s = Self.panel(s)
            s.navMove = .doors
            return s
        }
        #expect(Self.farthest(reads) > Self.middle - 2, "the menu cover went left to \(Self.farthest(reads))")
    }

    /// A MENU press while the doors open (the kind stays `.doors`, the way turns back).
    @Test func menuWhileTheDoorsOpen() async throws {
        let reads = try await Self.open("menu") { Move.go($0, to: [.main]) }
        #expect(Self.farthest(reads) > Self.middle - 2, "the menu cover went left to \(Self.farthest(reads))")
    }
}
