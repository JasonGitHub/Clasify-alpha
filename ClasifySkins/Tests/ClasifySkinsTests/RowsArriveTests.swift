import AppKit
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-337 on its live clock: a list's rows arrive when its load ends. The pictures of the arrival set
/// its age by hand (`loadEndAge`), so the clock itself (`LoadClock`) was never read. This test keeps
/// every value that the rows are drawn with, also one that shows for a single frame.
@MainActor @Suite(.serialized, .windowTurn) struct RowsArriveTests {
    static let rows = 6

    final class Model: ObservableObject {
        @Published var loading: Bool
        init(loading: Bool) { self.loading = loading }
    }

    /// Each drawing of the rows: how far each has arrived, 0 to 1.
    @MainActor final class Drawn { var rows: [[Double]] = [] }

    struct List: View {
        @ObservedObject var model: Model
        let drawn: Drawn
        var body: some View {
            LoadingRows(loading: model.loading, rows: RowsArriveTests.rows) { _ in
                Color.white
            } real: { arrived in
                let _ = drawn.rows.append((0..<RowsArriveTests.rows).map(arrived))
                Color.white
            }
        }
    }

    /// What is wrong with the drawings after a load's end; nil: nothing. The rows come top to bottom,
    /// none goes back, and they do not all stand there at once before any came part way.
    static func fault(_ drawn: [[Double]]) -> String? {
        var before = [Double](repeating: 0, count: rows), partWay = false
        for (n, now) in drawn.enumerated() {
            if zip(now, before).contains(where: { $0 < $1 }) { return "drawing \(n): a row went back, \(before) to \(now)" }
            if zip(now, now.dropFirst()).contains(where: { $0 < $1 }) { return "drawing \(n): a lower row came first, \(now)" }
            if now.contains(where: { $0 > 0 && $0 < 1 }) { partWay = true }
            if now.allSatisfy({ $0 == 1 }), !partWay { return "drawing \(n): all rows at once" }
            before = now
        }
        return before.allSatisfy { $0 == 1 } ? nil : "the rows never came: \(before)"
    }

    /// The control: the check sees a flash of the full rows, a cut, and rows that never come.
    @Test func theCheckSeesAFlashAndACut() {
        let none = [0.0, 0, 0, 0, 0, 0], all = [1.0, 1, 1, 1, 1, 1], half = [1, 0.8, 0.6, 0.4, 0.2, 0]
        #expect(Self.fault([none, half, all]) == nil)
        #expect(Self.fault([all, none, half, all]) != nil)
        #expect(Self.fault([none, all]) != nil)
        #expect(Self.fault([none, half]) != nil)
        #expect(Self.fault([none, Array(half.reversed()), all]) != nil)
    }

    /// Three loads in one view, as a list that is opened and read again.
    @Test func theRowsArriveAndNeverFlash() async throws {
        let model = Model(loading: true), drawn = Drawn()
        let window = TestWindow.open(size: CGSize(width: 150, height: 206), List(model: model, drawn: drawn).motionOn())
        defer { window.orderOut(nil); window.close() }
        for load in 1...3 {
            model.loading = true
            try await BrightnessFadeTests.wait(0.4)
            #expect(drawn.rows.last?.allSatisfy { $0 == 0 } == true, "load \(load): a row shows while it loads")
            drawn.rows = []
            model.loading = false
            try await BrightnessFadeTests.wait(1)
            print("rows arrive \(load): " + drawn.rows.map { row in row.map { String(format: "%.2f", $0) }.joined(separator: ",") }.joined(separator: " "))
            let fault = Self.fault(drawn.rows)
            #expect(fault == nil, "load \(load): \(fault ?? "")")
        }
    }

    /// A list that was read before draws its rows at once: no shapes and no arrival.
    @Test func aListThatIsReadShowsItsRowsAtOnce() async throws {
        let drawn = Drawn()
        let window = TestWindow.open(size: CGSize(width: 150, height: 206), List(model: Model(loading: false), drawn: drawn).motionOn())
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(0.4)
        #expect(!drawn.rows.isEmpty && drawn.rows.allSatisfy { $0.allSatisfy { $0 == 1 } })
    }
}
