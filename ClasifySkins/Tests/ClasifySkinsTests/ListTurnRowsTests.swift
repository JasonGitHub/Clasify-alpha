import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1510: a fast wheel turn in Songs on the phone's screen showed several songs' text in one row
/// place. This turns the list with the real reducer in a real window, reads the window after each step
/// and compares each row with a new window that shows the same state. Made-up names only.
@MainActor @Suite(.serialized, .windowTurn) struct ListTurnRowsTests {
    typealias Move = ReduceMotionOffMoveTests

    struct Scene: View {
        @ObservedObject var model: Move.Model
        let driver: MoveDriver
        var body: some View {
            DoorsCutTests.Scene(model: model, driver: driver, mode: .dark, art: Artwork { _ in nil }).id(model.reduceMotion)
        }
    }

    /// 40 titles that start with a number, then 12 for each letter; every third one is long.
    static func library() -> AppState {
        var s = LetterListsSnapshotTests().library()
        s.darkMode = .on
        let songs = (0..<352).map { n in
            let start = n < 40 ? String(format: "%02d", n) : String(UnicodeScalar(65 + UInt8((n - 40) / 12)))
            return ClasifyCore.Track(id: "r\(n)", title: start + String(format: " Song %03d", n) + (n % 3 == 0 ? " with a long name that does not fit" : ""),
                                     artist: "Artist \(n * 7 % 90)", duration: 200, album: Album(id: "applemusic:album:r\(n)", name: "R\(n)", artist: "A"))
        }
        s.library = [Playlist.libraryID, Playlist.songsID].map { Playlist(id: $0, name: "", tracks: songs) }
        s.stack = [Frame(screen: .main)]
        return s
    }

    struct Read { let step: Int, late: Double, state: AppState, before: AppState, image: CGImage }

    /// The share of row `i`'s pixels that differ, 0...1. Not the scroll bar, not the letter box.
    static func differs(_ a: CoverEdgeTests.Grey, _ b: CoverEdgeTests.Grey, row i: Int, of rows: Int) -> Double {
        guard a.width == b.width, a.height == b.height else { return 1 }
        let k = Double(a.width) / Pocket.screenWidth, list = Move.size.height - 19, height = list / Double(rows)
        let top = Int((19 + Double(i) * height + 2) * k), bottom = Int((19 + Double(i + 1) * height - 2) * k)
        var count = 0, all = 0
        for y in top..<min(bottom, a.height) {
            for x in Int(4 * k)..<Int(115 * k) { all += 1; if abs(a[x, y] - b[x, y]) > 50 { count += 1 } }
        }
        return Double(count) / Double(max(all, 1))
    }

    static func tick(_ driver: MoveDriver, _ seconds: Double) async throws {
        let end = CACurrentMediaTime() + seconds
        repeat {
            driver.tick(at: CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 120)
        } while CACurrentMediaTime() < end
    }

    static func turn(_ name: String, from start: Int, _ steps: [Int], gap: Double) async throws {
        let model = Move.Model(state: library(), reduceMotion: false), driver = MoveDriver()
        let window = TestWindow.open(size: Move.size, Scene(model: model, driver: driver))
        defer { window.orderOut(nil); window.close() }
        try await tick(driver, 0.5)
        var opened = Move.go(model.state, to: [.main, .tracks(playlist: Playlist.songsID)])
        opened.top.sel = start; opened.top.off = max(0, start - opened.shownRows + 1)
        model.state = opened
        try await tick(driver, 1)
        var reads: [Read] = []
        func send(_ action: Action) {
            let now = CACurrentMediaTime()
            _ = reduce(&model.state, action, Dependencies(now: { now }, random: { _ in 0 }))
        }
        for (i, d) in steps.enumerated() {
            let before = model.state, at = CACurrentMediaTime()
            if model.state.lettersFollowThumb { send(.wheelThumb(.moved)) }
            send(.wheel(d))
            let after = model.state
            for part in 1...2 {
                try await tick(driver, max(0.001, at + gap * Double(part) / 2 - CACurrentMediaTime()))
                if let image = CoverEdgeTests.windowImage(window) {
                    reads.append(Read(step: i, late: CACurrentMediaTime() - at, state: after, before: before, image: image))
                }
            }
        }
        send(.wheelThumb(.lifted))
        let last = model.state
        for _ in 0..<4 {
            try await tick(driver, 0.15)
            if let image = CoverEdgeTests.windowImage(window) { reads.append(Read(step: steps.count, late: 0.15, state: last, before: last, image: image)) }
        }
        // The same states in new views, at rest.
        let fresh = Move.Model(state: last, reduceMotion: false), other = MoveDriver()
        let still = TestWindow.open(size: Move.size, Scene(model: fresh, driver: other))
        defer { still.orderOut(nil); still.close() }
        var made: [Int: CoverEdgeTests.Grey] = [:]
        func picture(_ s: AppState) async throws -> CoverEdgeTests.Grey {
            let key = s.top.off * 10 + s.top.sel - s.top.off
            if let have = made[key] { return have }
            fresh.state = s
            fresh.reduceMotion.toggle()  // a new identity: no view of the last state is kept
            try await tick(other, 0.12)
            let grey = CoverEdgeTests.Grey(try #require(CoverEdgeTests.windowImage(still)))
            made[key] = grey
            return grey
        }
        var faults: [String] = []
        for r in reads {
            let now = CoverEdgeTests.Grey(r.image), a = try await picture(r.state), b = try await picture(r.before), rows = r.state.shownRows
            let new = (0..<rows).map { differs(now, a, row: $0, of: rows) }, old = (0..<rows).map { differs(now, b, row: $0, of: rows) }
            // The selected row's title moves (the marquee), so it is not compared.
            let sel = r.state.top.sel - r.state.top.off, was = r.before.top.sel - r.before.top.off
            let bad = { (d: [Double], skip: Int) in d.enumerated().contains { $0.offset != skip && $0.element > 0.01 } }
            if bad(new, sel) && bad(old, was) {
                faults.append("step \(r.step) \(Int(r.late * 1000)) ms sel \(r.state.top.sel) off \(r.state.top.off): " + new.map { String(format: "%.2f", $0) }.joined(separator: " "))
                DoorsCutTests.save(r.image, "list-turn-\(name)-\(r.step)-\(Int(r.late * 1000))")
            }
        }
        let offs = reads.map { "\($0.state.top.off)" }.joined(separator: ",")
        print("list turn \(name): \(reads.count) reads, first rows \(offs); \(faults.count) wrong: " + faults.joined(separator: "; "))
        #expect(reads.count > steps.count)
        #expect(faults.isEmpty, "\(name): \(faults.joined(separator: "; "))")
    }

    static let on = Array(repeating: 1, count: 24), back = Array(repeating: -1, count: 24)

    @Test func fromTheTop() async throws { try await Self.turn("top", from: 0, Self.on, gap: 0.05) }
    @Test func onAndBack() async throws { try await Self.turn("on-back", from: 0, Self.on + [-1, -1, 1, 1] + Self.back, gap: 0.05) }
    @Test func theLettersAndBack() async throws { try await Self.turn("letters", from: 0, Self.on + Self.on + Self.back + Self.back, gap: 0.045) }
    @Test func atTheEnd() async throws { try await Self.turn("end", from: 300, Self.on + Self.on + Self.back, gap: 0.045) }
}
