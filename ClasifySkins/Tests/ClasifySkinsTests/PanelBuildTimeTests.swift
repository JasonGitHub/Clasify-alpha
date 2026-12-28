import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1457 (report only): the turn of a Cover Flow cover to its song panel drops frames on Jason's
/// iPhone at the same two places. These tests step the turn and the flight by hand, one update at a
/// time, with 1, 10, 25 and 100 songs, and print the main thread's time at each step. The cause: the
/// panel built a row for every song, and about 9 fit. The tests check the rows it builds. The times
/// are printed, not checked: a CI Mac's speed changes.
@MainActor @Suite(.serialized, .windowTurn) struct PanelBuildTimeTests {
    final class Model: ObservableObject {
        @Published var place = 0.0
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let flight: Bool
        let state: AppState
        let panel: AlbumPanel.Shown
        var body: some View {
            Group {
                if flight {
                    CoverFly(fly: model.place, panel: panel, state: state)
                } else {
                    CoverFlowTurn(turn: model.place, panel: panel, state: state) { _ in Color.clear }
                }
            }
            .frame(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight - 19, alignment: .topLeading)
        }
    }

    /// The parts of the turn: before the middle, the step where the card turns over, two after it.
    static let steps = [0.0, 0.2, 0.4, 0.48, 0.52, 0.56, 0.6, 0.8, 1.0]
    static let songs = [1, 10, 25, 100]
    static let rounds = 5

    /// The phone's measures at the Pro Max's size (`CoverSizeTests.proMax`).
    static var measures: PocketMeasures {
        var m = PocketMeasures.phone
        m.pointsPerUnit = 440 * PhoneLook.screenShare / 300
        return m
    }

    @Test func theTurnBuildsOnlyTheRowsOnScreen() throws { try measure(flight: false) }
    @Test func theFlightBuildsOnlyTheRowsOnScreen() throws { try measure(flight: true) }

    /// The way before #1457: the same count sees a row for each of the 100 songs.
    @Test(arguments: [false, true]) func theCountSeesEveryRowOfTheOldWay(flight: Bool) throws {
        try measure(flight: flight, everyRow: true)
    }

    private func measure(flight: Bool, everyRow: Bool = false) throws {
        PlayLog.shared.start()
        let name = flight ? "flight" : "turn"
        let size = CGSize(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight - 19)
        for count in Self.songs {
            let (state, art) = PocketSnapshotTests().panelState(
                .init(name: "time", dark: false, songs: count, scrolled: false, sel: 0), phone: true)
            let panel = try #require(AlbumPanel.Shown(state))
            #expect(panel.text(in: state).songs.count == count)
            let model = Model()
            let window = TestWindow.open(size: size, Scene(model: model, flight: flight, state: state, panel: panel)
                .environment(\.artwork, art)
                .environment(\.panelBuildsEveryRow, everyRow)
                .environment(\.pocketMeasures, Self.measures))
            defer { window.close() }
            _ = update(window)
            var there = [[Double]](repeating: [], count: Self.steps.count), back = there
            for _ in 0..<Self.rounds {
                for (i, step) in Self.steps.enumerated() {
                    model.place = step
                    there[i].append(update(window))
                }
                for (i, step) in Self.steps.enumerated().reversed() {
                    model.place = step
                    back[i].append(update(window))
                }
            }
            // The rig works: the update at the middle does some work (0.0 ms: no update ran).
            #expect((there[4].max() ?? 0) > 0.05, "\(name), \(count) songs: the step after the middle drew nothing")
            print("panel time \(name)\(everyRow ? " (every row)" : ""), \(count) songs, there: \(Self.line(there))")
            print("panel time \(name)\(everyRow ? " (every row)" : ""), \(count) songs, back: \(Self.line(back))")
        }
        let lines = PlayLog.shared.text.split(separator: "\n").filter { $0.contains("song panel built (\(name))") }
        for line in lines { print(line) }
        for count in Self.songs {
            // 9 rows fit at the list's top, so 9 are on screen.
            let built = everyRow ? count : min(count, 9)
            #expect(lines.contains { $0.contains("): \(count) songs, \(built) rows built, \(min(count, 9)) fit, ") },
                    "\(name), \(count) songs: \(built) rows expected")
        }
    }

    /// One update of the window, its layout and its drawing: the main thread's own (CPU) time, in
    /// milliseconds. SwiftUI makes the update at the end of a run loop pass, so the loop must run
    /// and be about to wait: a pass with a 0 s limit never waits, and the first Mac run read 0.0 ms
    /// at every step. The CPU clock leaves the wait out.
    private func update(_ window: NSWindow) -> Double {
        let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        for _ in 0..<2 { _ = CFRunLoopRunInMode(.defaultMode, 0.002, false) }
        window.contentView?.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        CATransaction.flush()
        return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1_000_000
    }

    /// "0.48: 0.6, 0.52: 41.0": each step's middle time.
    private static func line(_ times: [[Double]]) -> String {
        zip(steps, times).map { step, all in
            "\(step): \(String(format: "%.1f", all.sorted()[all.count / 2]))"
        }.joined(separator: ", ") + " ms"
    }

    @Test func theLogLineHasCountsAndTimesOnly() {
        #expect(PanelBuild.line(copy: "turn", songs: 100, built: 10, shown: 9, seconds: 0.0437)
            == "song panel built (turn): 100 songs, 10 rows built, 9 fit, 43.7 ms")
        #expect(PanelBuild.line(copy: "flight", songs: 1, built: 1, shown: 9, seconds: 0.001)
            == "song panel built (flight): 1 songs, 1 rows built, 1 fit, 1.0 ms")
    }
}
