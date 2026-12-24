import Foundation
import Testing

@testable import ClasifyCore

/// Repeat work (log only): the library change detail line.
@Suite struct LibraryChangeLineTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    @Test func theSamePlaylistsAreNoChange() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSamePlaylistsAreNoChange") }

        let list: [(id: String, modified: Date?)] = [("a", t0), ("b", t0)]
        #expect(LibraryChangeLine.playlists(old: list, new: list)
            == "playlists 2 -> 2, new 0, gone 0, newer 0, dates known 2 of 2")
    }

    @Test func addedGoneAndNewerAreCounted() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) addedGoneAndNewerAreCounted") }

        let old: [(id: String, modified: Date?)] = [("a", t0), ("b", t0), ("c", nil)]
        let new: [(id: String, modified: Date?)] = [("a", t0 + 5), ("c", t0), ("d", nil)]
        #expect(LibraryChangeLine.playlists(old: old, new: new)
            == "playlists 3 -> 3, new 1, gone 1, newer 2, dates known 2 of 3")
    }

    @Test func noKeptListSaysSo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noKeptListSaysSo") }

        #expect(LibraryChangeLine.playlists(old: nil, new: [("a", nil)]) == "playlists 1, none kept before")
    }

    @Test func theChangeTimeIsSetAgainstTheLastSongStart() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theChangeTimeIsSetAgainstTheLastSongStart") }

        #expect(LibraryChangeLine.sincePlay(modified: t0 + 0.52, lastPlaying: t0) == "library changed 520 ms after the last song start")
        #expect(LibraryChangeLine.sincePlay(modified: t0, lastPlaying: nil) == "last song start -")
    }
}
