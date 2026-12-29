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

    @Test func theCheckSeesAFlashAndAWrongOrder() {
        #expect(Self.fault([[0, 0], [0.7, 0.5], [1, 1]]) == nil)
        #expect(Self.fault([[1, 1], [0.2, 0], [1, 1]]) != nil)
        #expect(Self.fault([[0, 0], [0.3, 0.7], [1, 1]]) != nil)
        #expect(Self.fault([[0, 0], [0.7, 0.5]]) != nil)
        #expect(Self.partWay([[0, 0], [0.7, 0.5]]) && !Self.partWay([[0, 0], [1, 1]]))
    }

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

    @Test(arguments: [false, true], [1, 0.75]) func theSongsComeTopToBottomInTheOpenPanel(dark: Bool, turn: Double) async throws {
        let (loading, read, art) = Self.states(dark: dark), parts = Self.parts(turn)
        #expect(AlbumPanel.Shown(loading)?.loading == true && AlbumPanel.Shown(read)?.loading == false)
        #expect(AlbumPanel.Shown(loading)?.text(in: loading).songs.count == 1)
        let still = Rig(read, art, turn: turn, dark: dark), rig = Rig(loading, art, turn: turn, dark: dark)
        defer { still.close(); rig.close() }
        try await BrightnessFadeTests.wait(0.6)
        let end = try still.bytes().p
        var seen = false
        for load in 1...5 where !seen {  // a slow runner can miss the 0.56 s
            let reads = try await Self.reads(rig, loading, read, end: end, parts: parts)
            print("panel rows arrive \(dark ? "dark" : "light"), turn \(turn), load \(load): "
                + reads.map { $0.map { String(format: "%.2f", $0) }.joined(separator: ",") }.joined(separator: " "))
            let fault = Self.fault(reads)
            #expect(fault == nil, "dark \(dark), turn \(turn), load \(load): \(fault ?? "")")
            seen = Self.partWay(reads)
        }
        #expect(seen, "no read with a row part way in 5 loads: the rows cut in")
        let last = try rig.bytes().p
        #expect(PixelDiff.count(last, end, over: 12) == 0, "the panel does not end as one whose songs were there before")
    }

    /// The control: with the arrival's age set past its end the rows cut in, and the check says so.
    @Test func theCheckSeesRowsThatCutIn() async throws {
        let (loading, read, art) = Self.states(dark: false), parts = Self.parts(1)
        let still = Rig(read, art, turn: 1, dark: false), rig = Rig(loading, art, turn: 1, dark: false, age: 10)
        defer { still.close(); rig.close() }
        try await BrightnessFadeTests.wait(0.6)
        let reads = try await Self.reads(rig, loading, read, end: still.bytes().p, parts: parts)
        #expect(!Self.partWay(reads), "\(reads)")
        #expect(Self.fault(reads) == nil, "\(reads)")
    }

    /// The songs come before the card is half round: the panel shows them at once, with no shapes.
    @Test func songsThatComeBeforeTheMiddleOfTheTurnAreThereAtOnce() async throws {
        let (loading, read, art) = Self.states(dark: false)
        let still = Rig(read, art, turn: 1, dark: false), rig = Rig(loading, art, turn: 0.3, dark: false)
        defer { still.close(); rig.close() }
        try await BrightnessFadeTests.wait(0.6)
        rig.model.state = read
        try await BrightnessFadeTests.wait(0.1)
        rig.model.turn = 1
        try await BrightnessFadeTests.wait(0.05)
        let first = try rig.bytes().p, end = try still.bytes().p
        #expect(PixelDiff.count(first, end, over: 12) == 0, "the first read of the panel is not its rows")
    }
}
