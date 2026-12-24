import Foundation
import Synchronization
import Testing
@testable import ClasifyCore

/// CLA-230: the iPhone's play log keeps its last lines in memory, and is off until started.
@Suite struct PlayLogTests {
    let day = Date(timeIntervalSince1970: 3600 * 5 + 60 * 7 + 9.042)  // 05:07:09.042 UTC

    @Test func anOffLogKeepsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOffLogKeepsNothing") }

        let log = PlayLog(capacity: 3)
        var built = false
        log.add({ built = true; return "x" }(), at: day)
        #expect(!log.isOn && log.text.isEmpty && !built)  // the line is not even built
    }

    @Test func linesHaveTheTimeAndTheOldestGoWhenFull() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) linesHaveTheTimeAndTheOldestGoWhenFull") }

        let log = PlayLog(capacity: 3)
        log.start()
        for n in 1...5 { log.add("line \(n)", at: day) }
        let lines = log.text.split(separator: "\n").map(String.init)
        #expect(lines.count == 3)
        #expect(lines.map { $0.split(separator: " ", maxSplits: 1).last.map(String.init) } == ["line 3", "line 4", "line 5"])
        #expect(PlayLog.time(day, in: TimeZone(identifier: "UTC")!) == "05:07:09.042")
    }

    /// #836: the Mac copies each line to the system log, and the lines with a name say so.
    @Test func theEchoGetsEachLineAndWhetherItCarriesNames() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theEchoGetsEachLineAndWhetherItCarriesNames") }

        let log = PlayLog(capacity: 3)
        let got = EchoLines()
        log.start { line, names in got.lines.withLock { $0.append((line, names)) } }
        log.add("popular artist: no catalog song ID (3 songs), own songs", at: day)
        log.add("player load 4 read by ID, queue the one song Hey Jude", at: day)
        let lines = got.lines.withLock { $0 }
        #expect(lines.map(\.1) == [false, true])
        #expect(lines.first?.0.hasSuffix(" popular artist: no catalog song ID (3 songs), own songs") == true)
        #expect(log.text.split(separator: "\n").count == 2)  // the ring keeps them too
    }

    @Test func onlyTheLinesWithNamesCarryNames() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyTheLinesWithNamesCarryNames") }

        for line in [
            "poll entry abc Hey Jude as 12, status playing",
            "player load 4 read by ID, queue the one song Hey Jude",
            "playlist cover Road Trip: loaded, catalog",
            "playlist Road Trip: no song with a cover",
            "playlist Road Trip: cover from its first song",
            "playlist Road Trip: cover kept from the last read",
            "playlist list in: 20 playlists: cover kept from the last read",
            "playlist Road Trip: art is1-ssl.mzstatic.com, params catalogId=pl.,id",
            "playlist list in: 20 playlists: art x, params y",  // a name that starts like a fixed line
            "playlist list in: 20 playlists: no song with a cover",
            "playlist song covers came late: one reread: cover from its first song",
            "playlist cover list in: 2: loaded, catalog",
        ] { #expect(PlayLog.carriesNames(line), "\(line)") }
        for line in [
            "popular artist: no catalog song ID (3 songs), own songs",
            "outside album: catalog ID from ISRC, 10 songs (2 not playable)",
            "player load 4 queue 12 songs from row 3",
            "playlist list in: 20 playlists",
            "playlist list not kept: 1 of 20 with no name",
            "playlist covers from catalog data: 3 of 20 found, 2 ms",
            "playlist read with no name or no songs: has name, 0 songs",
            "playlist song covers came late: one reread",
            "playlists to the store: 3 of 20 with a cover",
            "catalog playlist cover: ok",
            "send load track 1 list - row 2 on songs autoplay true gen 3",
            "playlist covers: rest -> first cover 20 ms (read none, order -, library read running -, reads waiting -, cover memory), library - songs",
            "playlist covers: late for a passed playlist, read 1200 ms, reads waiting 0",
        ] { #expect(!PlayLog.carriesNames(line), "\(line)") }
        // CLA-399: a playlist named "covers" keeps its name lines private.
        for line in ["playlist covers: no song with a cover", "playlist covers: art x, params y", "playlist cover covers: loaded, catalog"] {
            #expect(PlayLog.carriesNames(line), "\(line)")
        }
    }

    @Test func thePlaySettingsAreOneLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlaySettingsAreOneLine") }

        var settings = Settings()
        settings.shuffle = true
        settings.songsScope = .libraryOnly
        #expect(settings.playValues == "settings library Library only, cover flow All, shuffle true, repeat Off")
    }

    /// The Store writes each effect to the player, the engine's reports and a settings change.
    @MainActor @Test func theStoreLogsWhatItSendsToThePlayer() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreLogsWhatItSendsToThePlayer") }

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

/// The lines that the echo got, with their names flag.
private final class EchoLines: Sendable {
    let lines = Mutex<[(String, Bool)]>([])
}
