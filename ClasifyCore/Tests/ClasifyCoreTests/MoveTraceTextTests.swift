import Foundation
import Testing
@testable import ClasifyCore

/// The iPhone's move trace: one play log line per move, and the full trace in the Simulator walk only.
@Suite struct MoveTraceTextTests {
    let ticks: [MoveTraceText.Tick] = [
        .init(at: 1, places: "e 414.2 s 24.3"), .init(at: 27, places: "e 316.7 s -73.1"),
        .init(at: 40, places: "e 235.3 s -154.6"), .init(at: 57, places: "e 218.6 s -366.9"),
    ]

    @Test func aMoveIsOneLineWithItsLongestStep() {
        #expect(MoveTraceText.summary("pop", seq: 3, clocked: true, length: 0.28, ticks: ticks, sides: 320)
            == "move trace pop: seq 3, clocked yes, length 280 ms, ticks 4, sides 320, longest step 26 ms to 27 ms: e 316.7 s -73.1")
    }

    @Test func withFewerThanTwoTicksThereIsNoStep() {
        for count in [0, 1] {
            #expect(MoveTraceText.summary("push", seq: 1, clocked: false, length: 0.35, ticks: Array(ticks.prefix(count)), sides: 2)
                == "move trace push: seq 1, clocked no, length 350 ms, ticks \(count), sides 2")
        }
    }

    /// The walk's lines keep the form that scripts/simwalk/check.py reads.
    @Test func theWalkGetsEveryTickAndSideInLinesOfAtMost800() {
        let sides = (0..<40).map { "\($0) push in seq 3 m 0.56 p 0.81 s 0.19 c 90 moves 1 2 3" }
        let lines = MoveTraceText.details("pop", seq: 3, ticks: ticks, sides: sides)
        #expect(lines.first == "move trace pop seq 3 ticks 1 of 1: 1 e 414.2 s 24.3; 27 e 316.7 s -73.1; 40 e 235.3 s -154.6; 57 e 218.6 s -366.9")
        #expect(lines.count == 4 && lines.last?.hasPrefix("move trace pop seq 3 sides 3 of 3: ") == true)
        #expect(lines.allSatisfy { $0.count <= 840 })
    }

    /// The app's own code: a trace writes one line, and the rest only behind `full`, which only the
    /// Simulator walk's build turns on.
    @Test func onlyTheSimulatorWalkWritesMoreThanOneLine() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let code = try String(contentsOf: root.appendingPathComponent("ClasifyPhone/MoveTrace.swift"), encoding: .utf8)
        let walk = try #require(code.components(separatedBy: "    #if SIM_WALK\n").dropFirst().first)
        let builds = walk.components(separatedBy: "    #endif")[0].components(separatedBy: "    #else\n")
        #expect(builds.count == 2 && builds[0].contains("static let full = true") && builds.last?.contains("static let full = false") == true)
        let start = try #require(code.range(of: "private func flush()")), rest = code[start.upperBound...]
        let flush = rest.prefix(upTo: try #require(rest.range(of: "\n    }\n")).lowerBound)
        let parts = flush.components(separatedBy: "if Self.full {")
        #expect(parts.count == 2 && parts[0].components(separatedBy: "PlayLog.shared.add(").count == 2)
        #expect(parts.last?.components(separatedBy: "PlayLog.shared.add(").count == 2)
    }
}
