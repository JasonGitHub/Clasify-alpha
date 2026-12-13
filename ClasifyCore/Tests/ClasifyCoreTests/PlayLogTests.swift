import Foundation
import Testing
@testable import ClasifyCore

/// CLA-230: the iPhone's play log keeps its last lines in memory, and is off until started.
@Suite struct PlayLogTests {
    let day = Date(timeIntervalSince1970: 3600 * 5 + 60 * 7 + 9.042)  // 05:07:09.042 UTC

    @Test func anOffLogKeepsNothing() {
        let log = PlayLog(capacity: 3)
        var built = false
        log.add({ built = true; return "x" }(), at: day)
        #expect(!log.isOn && log.text.isEmpty && !built)  // the line is not even built
    }

    @Test func linesHaveTheTimeAndTheOldestGoWhenFull() {
        let log = PlayLog(capacity: 3)
        log.start()
        for n in 1...5 { log.add("line \(n)", at: day) }
        let lines = log.text.split(separator: "\n").map(String.init)
        #expect(lines.count == 3)
        #expect(lines.map { $0.split(separator: " ", maxSplits: 1).last.map(String.init) } == ["line 3", "line 4", "line 5"])
        #expect(PlayLog.time(day, in: TimeZone(identifier: "UTC")!) == "05:07:09.042")
    }

    @Test func thePlaySettingsAreOneLine() {
        var settings = Settings()
        settings.shuffle = true
        settings.songsScope = .libraryOnly
        #expect(settings.playValues == "settings library Library only, cover flow All, shuffle true, repeat Off")
    }

    /// The Store writes each effect to the player, the engine's reports and a settings change.
    @MainActor @Test func theStoreLogsWhatItSendsToThePlayer() {
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: playing(), env: Dependencies(now: { 0 }, random: { _ in 0 }))
        let log = PlayLog()
        log.start()
        store.playLog = log
        store.send(.play)
        store.send(.menu)  // back to the list, then the third row
        store.send(.wheel(2))
        store.send(.select)
        store.send(.trackEnded(generation: 1))
        let text = log.text
        #expect(text.contains("send pause"))
        #expect(text.contains("send load track") && text.contains(" row 2 on "), "\(text)")
        #expect(text.contains("engine ended gen 1"))
    }
}
