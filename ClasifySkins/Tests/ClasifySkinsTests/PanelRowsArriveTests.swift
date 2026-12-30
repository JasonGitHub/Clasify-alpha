import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The open song panel of Cover Flow when its album's songs come late (CLA-337): the shapes give way to
/// the rows, top to bottom. `RowsArriveTests` reads the clock alone; this reads the panel itself, in a
/// real window, at rest and while the card still turns.
@MainActor @Suite(.serialized, .windowTurn) struct PanelRowsArriveTests {
    static let size = CGSize(width: 300, height: 285)
    static let rows = 6
    /// A read may be this far off: the sweep runs over the rows while they arrive.
    static let slack = 0.15

    final class Model: ObservableObject {
        @Published var state: AppState
        @Published var turn: Double
        init(_ state: AppState, turn: Double) { (self.state, self.turn) = (state, turn) }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        var body: some View {
            CoverFlowTurn(turn: model.turn, panel: AlbumPanel.Shown(model.state), state: model.state) { _ in Color.clear }
                .frame(width: PanelRowsArriveTests.size.width, height: PanelRowsArriveTests.size.height, alignment: .topLeading)
        }
    }

    @MainActor struct Rig {
        let model: Model, window: NSWindow

        /// `age`: the control, a set age of the arrival in place of the clock's.
        init(_ state: AppState, _ art: Artwork, turn: Double, dark: Bool, age: Double? = nil) {
            model = Model(state, turn: turn)
            window = TestWindow.open(size: PanelRowsArriveTests.size, Scene(model: model)
                .environment(\.pocketMeasures, .phone).environment(\.pocketPalette, dark ? .dark : .white)
                .environment(\.artwork, art).environment(\.loadEndAge, age).motionOn())
        }

        func bytes() throws -> (p: [UInt8], width: Int) {
            let image = try #require(CoverEdgeTests.windowImage(window), "no window picture")
            return (try #require(K3DRimTests.rgba(image, image.width, image.height)), image.width)
        }

        func close() { window.orderOut(nil); window.close() }
    }

    /// The panel with ten songs, and the same one while the album is still read: one of its songs is known.
    static func states(dark: Bool) -> (loading: AppState, read: AppState, art: Artwork) {
        let (read, art) = PocketSnapshotTests().panelState(.init(name: "late", dark: dark, songs: 10, scrolled: false, sel: 0), phone: true)
        var loading = read
        loading.top.loading = true
        for l in loading.library.indices { loading.library[l].tracks.removeAll { $0.id.hasPrefix("e3-") && $0.id != "e3-0" } }
        return (loading, read, art)
    }

    /// How far each part of the picture came from `start` (the shapes, 0) to `end` (the rows, 1), from
    /// the pixels that differ clearly. At rest a part is a row; while the card turns, the whole panel.
    static func arrived(_ now: [UInt8], from start: [UInt8], to end: [UInt8], width: Int, parts: [ClosedRange<Double>]) throws -> [Double] {
        try #require(now.count == start.count && now.count == end.count)
        let scale = Double(width) / size.width
        return try parts.map { part in
            var sum = 0.0, count = 0
            for y in Int(part.lowerBound * scale)..<Int(part.upperBound * scale) {
                for x in 0..<width {
                    let i = (y * width + x) * 4 + 1
                    let a = Double(start[i]), b = Double(end[i])
                    guard abs(b - a) > 60 else { continue }
                    sum += (Double(now[i]) - a) / (b - a)
                    count += 1
                }
            }
            try #require(count > 20, "the shapes and the rows look the same at \(part)")
            return sum / Double(count)
        }
    }

    /// What is wrong with the reads after the songs came; nil: nothing. No part goes back, no lower row
    /// is ahead, and the rows end at full.
    static func fault(_ reads: [[Double]]) -> String? {
        var before: [Double]?
        for (n, now) in reads.enumerated() {
            if let before, zip(now, before).contains(where: { $0 < $1 - slack }) { return "read \(n): went back, \(before) to \(now)" }
            if zip(now, now.dropFirst()).contains(where: { $0 < $1 - slack }) { return "read \(n): a lower row came first, \(now)" }
            before = now
        }
        guard let before else { return "no reads" }
        return before.allSatisfy { abs($0 - 1) < 0.02 } ? nil : "the rows never came: \(before)"
    }

    static func partWay(_ reads: [[Double]]) -> Bool { reads.contains { $0.contains { $0 > 0.2 && $0 < 0.8 } } }


    /// Every read of one arrival in `rig`, until 0.4 s after its end.
    private static func reads(_ rig: Rig, _ loading: AppState, _ read: AppState, end: [UInt8], parts: [ClosedRange<Double>]) async throws -> [[Double]] {
        rig.model.state = loading
        try await BrightnessFadeTests.wait(0.5)
        let start = try rig.bytes()
        rig.model.state = read
        var out: [[Double]] = []
        let clock = ContinuousClock(), begun = clock.now
        while clock.now - begun < .seconds(LoadingRows<EmptyView, EmptyView>.length(rows: 10) + 0.4) {
            try await BrightnessFadeTests.wait(0.02)
            out.append(try arrived(rig.bytes().p, from: start.p, to: end, width: start.width, parts: parts))
        }
        return out
    }

    /// The panel's rows at rest, and the whole card part way through its turn.
    static func parts(_ turn: Double) -> [ClosedRange<Double>] {
        let m = PocketMeasures.phone, top = Double(AlbumPanel.top + m.panelBar), row = Double(m.panelRow)
        guard turn == 1 else { return [top...(top + row * 6)] }
        return (0..<rows).map { (top + row * Double($0) + 2)...(top + row * Double($0 + 1) - 2) }
    }


    /// The control: with the arrival's age set past its end the rows cut in, and the check says so.

    /// The songs come before the card is half round: the panel shows them at once, with no shapes.
}
