import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1425: a large library shows its names first, and the covers land while a person already turns Cover
/// Flow. Other tests draw the strip with all covers there, or at rest. This one moves the strip in a
/// real window while covers land in it, next to two windows at the same place: one with no cover and
/// one with all. A cover that lands fades in over its square, so each pixel lies between those two:
/// a cover that jumps, blinks or shows the ground through does not. Made-up names, drawn covers.
@MainActor @Suite(.serialized, .windowTurn) struct CoversLandInFlowTests {
    final class Model: ObservableObject {
        @Published var state: AppState
        init(_ state: AppState) { self.state = state }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let art: Artwork
        var body: some View {
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketPalette, .set(model.state.phoneLook))
                .environment(\.pocketMeasures, .phone)
                .environment(\.artwork, art)
                .environment(\.animationTime, 1)
                .motionOn()
                .frame(width: CoversLandInFlowTests.size.width, height: CoversLandInFlowTests.size.height, alignment: .topLeading)
                .clipped()
        }
    }

    static let size = CGSize(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight)
    static let start = 512, steps = 30, waves = 5

    @MainActor final class Rig {
        let model: Model
        let window: NSWindow

        /// `place` 0, 1, 2: side by side. A window under another one may stop drawing (`TestWindow`),
        /// and its picture would then stay at an earlier step.
        init(_ state: AppState, _ art: Artwork, place: Int) {
            model = Model(state)
            window = TestWindow.make(size: CoversLandInFlowTests.size)
            window.setFrameOrigin(NSPoint(x: 4 + Double(place) * (CoversLandInFlowTests.size.width + 4), y: 100))
            TestWindow.show(window, Scene(model: model, art: art))
        }

        func close() { window.orderOut(nil); window.close() }

        /// The strip at `pos`, as a finger holds it there.
        func show(_ state: AppState, at pos: Double) {
            var s = state
            s.flowGesture = .drag(start: pos, travel: 0)
            model.state = s
        }

        func bytes() throws -> [UInt8] {
            let image = try #require(CoverEdgeTests.windowImage(window), "no window picture")
            return try #require(K3DRimTests.rgba(image, image.width, image.height))
        }
    }

    /// The bytes of `now` that lie outside `empty`...`full` by more than 16, and those well inside:
    /// more than 24 from both ends.
    static func judge(_ now: [UInt8], _ empty: [UInt8], _ full: [UInt8]) throws -> (outside: Int, between: Int) {
        try #require(now.count == empty.count && now.count == full.count)
        var outside = 0, between = 0
        now.withUnsafeBufferPointer { now in empty.withUnsafeBufferPointer { empty in full.withUnsafeBufferPointer { full in
            for i in 0..<now.count {
                let n = Int(now[i]), low = Int(min(empty[i], full[i])), high = Int(max(empty[i], full[i]))
                if n < low - 16 || n > high + 16 { outside += 1 }
                if n > low + 24 && n < high - 24 { between += 1 }
            }
        } } }
        return (outside, between)
    }

    /// Where the bytes outside lie, in points, by how much, and the columns that hold most of them.
    static func place(_ now: [UInt8], _ empty: [UInt8], _ full: [UInt8]) -> String {
        let scale = (Double(now.count / 4) / (size.width * size.height)).squareRoot(), width = Int((size.width * scale).rounded())
        var columns: [Int: Int] = [:], rows: [Int] = [], darker = 0, lighter = 0, most = 0
        for i in 0..<now.count {
            let n = Int(now[i]), low = Int(min(empty[i], full[i])), high = Int(max(empty[i], full[i]))
            guard n < low - 16 || n > high + 16 else { continue }
            if n < low { darker += 1 } else { lighter += 1 }
            most = max(most, low - n, n - high)
            columns[i / 4 % width, default: 0] += 1
            rows.append(i / 4 / width)
        }
        guard let top = rows.min(), let bottom = rows.max() else { return "none" }
        let best = columns.sorted { $0.value > $1.value }.prefix(6).map { "x \(Double($0.key) / scale): \($0.value)" }
        return "darker \(darker), lighter \(lighter), most \(most) levels, y \(Double(top) / scale) to \(Double(bottom) / scale), \(columns.count) columns: "
            + best.joined(separator: ", ")
    }

    /// The covers land in the update that also moves the strip, or in one of their own just before it.
    enum Landing: CaseIterable, Sendable { case withTheStep, beforeTheStep }

    /// The live picture, the empty and the full one, and the pixels outside in red, for a person to look at.
    static func save(_ pictures: [(String, [UInt8])], outside: [UInt8], _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let scale = (Double(outside.count / 4) / (size.width * size.height)).squareRoot(), width = Int((size.width * scale).rounded())
        for (part, bytes) in pictures + [("outside", outside)] {
            let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
            let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
            let image = try #require(CGImage(
                width: width, height: bytes.count / 4 / width, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: false,
                intent: .defaultIntent))
            if let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("covers-land-\(name)-\(part).png"))
            }
        }
    }

    /// `now` in half its strength, with each pixel outside in red.
    static func mask(_ now: [UInt8], _ empty: [UInt8], _ full: [UInt8]) -> [UInt8] {
        var out = now.map { $0 / 2 + 64 }
        for i in 0..<now.count where i % 4 != 3 {
            let n = Int(now[i]), low = Int(min(empty[i], full[i])), high = Int(max(empty[i], full[i]))
            guard n < low - 16 || n > high + 16 else { continue }
            let p = i / 4 * 4
            out[p] = 255; out[p + 1] = 0; out[p + 2] = 0
        }
        return out
    }

    @Test(arguments: [ScreenGlass.white, .dark], Landing.allCases)
    func aCoverThatLandsInATurnFadesInItsPlace(look: ScreenGlass, landing: Landing) async throws {
        #expect(CoverArt.softFadeTime == 0.2)
        CoverArt.softFadeTime = 1  // so that a slow runner still reads it part way
        defer { CoverArt.softFadeTime = 0.2 }
        let library = ListFirstSnapshotTests(), art = try library.artwork()
        /// The covers that landed by `wave`: none at 0, all at `waves`.
        let states = try (0...Self.waves).map { wave in
            var s = try library.state(.coverFlow, sel: Self.start, covers: { $0 * 2 % Self.waves < wave })
            s.phoneLook = look
            return s
        }
        let empty = Rig(states[0], art, place: 0), full = Rig(states[Self.waves], art, place: 1), live = Rig(states[0], art, place: 2)
        defer { empty.close(); full.close(); live.close() }
        for rig in [empty, full, live] { rig.show(rig.model.state, at: Double(Self.start)) }
        try await BrightnessFadeTests.wait(0.6)
        for (name, rig) in [("empty", empty), ("full", full), ("live", live)] {
            #expect(TestWindow.shown(rig.window), "the \(name) window shows nowhere, so its picture may be old")
        }

        var saved = false, landed = 0, before = Double(Self.start)
        var part = 0, line: [String] = [], last = (outside: 0, between: 0)
        for step in 0...Self.steps {
            let pos = Double(Self.start) + Double(step) * 0.2  // six covers on
            let wave = min(Self.waves, (step + 4) / 5)
            if landing == .beforeTheStep && wave != landed {
                live.show(states[wave], at: before)
                try await BrightnessFadeTests.wait(1.0 / 30)
            }
            landed = wave
            before = pos
            empty.show(states[0], at: pos)
            full.show(states[Self.waves], at: pos)
            live.show(states[wave], at: pos)
            try await BrightnessFadeTests.wait(1.0 / 30)
            let now = try live.bytes(), none = try empty.bytes(), all = try full.bytes()
            last = try Self.judge(now, none, all)
            if last.outside > 0 { print("covers land in Cover Flow \(look), \(landing), step \(step), outside: " + Self.place(now, none, all)) }
            if last.outside >= now.count / 2_000 && !saved {
                saved = true
                try Self.save([("live", now), ("empty", none), ("full", all)], outside: Self.mask(now, none, all), "\(look)-\(landing)-step\(step)")
            }
            line.append("\(wave):\(last.outside):\(last.between)")
            if last.between > 400 { part += 1 }
            #expect(last.outside < now.count / 2_000, "\(look), \(landing), step \(step): \(last.outside) bytes of \(now.count) are neither square, cover nor between")
        }
        print("covers land in Cover Flow \(look), \(landing): landed:outside:between " + line.joined(separator: " "))
        #expect(part >= 4, "\(look): only \(part) reads with a cover part way: the covers cut in")

        try await BrightnessFadeTests.wait(1.5)
        let end = try live.bytes(), all = try full.bytes()
        #expect(PixelDiff.count(end, all, over: 12) == 0, "\(look): at rest \(PixelDiff.count(end, all, over: 12)) bytes differ from the strip with all covers")

        // The control: the same strip a fifth of a place on is seen as a jump.
        live.show(states[Self.waves], at: Double(Self.start) + Double(Self.steps + 1) * 0.2)
        try await BrightnessFadeTests.wait(0.3)
        let jump = try Self.judge(live.bytes(), empty.bytes(), all)
        #expect(jump.outside > end.count / 200, "the check does not see a jump: \(jump.outside) bytes")
    }
}
