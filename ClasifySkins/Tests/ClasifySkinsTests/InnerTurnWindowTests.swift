import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1267 way B (Builder 5's Duo run 51587941163): once the skin was drawn turned, the window's
/// size reader read 951 x 951 and 669 x 951 in turn (4,784 lines). In a real 669 x 951 window,
/// the reader must read the window only, the turned skin must be laid out at 951 x 669, and a
/// skin not turned must get the window's size as before.
@MainActor @Suite(.serialized, .windowTurn) struct InnerTurnWindowTests {
    /// The sizes read, in order.
    @MainActor final class Reads {
        var window: [CGSize] = []
        var skin: [CGSize] = []
    }

    /// The window `InnerTurnWindow` in a borderless 669 x 951 window, with a skin that records its
    /// own size, after the window has laid out and drawn.
    func host(_ turn: InnerTurn) async throws -> Reads {
        let reads = Reads()
        let size = CGSize(width: 669, height: 951)
        let view = InnerTurnWindow(turn: turn, size: size, read: { reads.window.append($0) }) {
            GeometryReader { geo in
                Color.red.onChange(of: geo.size, initial: true) { _, size in reads.skin.append(size) }
            }
        }
        let window = TestWindow.open(size: size, view)
        defer { window.close() }
        for _ in 0..<10 {
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
        }
        print("InnerTurnWindow \(turn): window reads \(reads.window.map { "\(Int($0.width))x\(Int($0.height))" }), "
              + "skin reads \(reads.skin.map { "\(Int($0.width))x\(Int($0.height))" })")
        return reads
    }

    @Test func theWindowReaderBesideATurnedSkinReadsOnlyTheWindow() async throws {
        let reads = try await host(.left)
        #expect(!reads.window.isEmpty)
        #expect(reads.window.allSatisfy { $0 == CGSize(width: 669, height: 951) }, "\(reads.window)")
        #expect(reads.skin.last == CGSize(width: 951, height: 669))
    }

    @Test func aSkinNotTurnedGetsTheWindowAsBefore() async throws {
        let reads = try await host(.none)
        #expect(reads.window.last == CGSize(width: 669, height: 951))
        #expect(reads.skin.last == CGSize(width: 669, height: 951))
    }
}
