import Testing
@testable import ClasifyCore

/// CLA-352 (log only): which kinds of song the player's queue holds, so the play log shows which
/// entries MusicKit keeps after a top-up, and what ID the playlist-only songs carry.
@Suite struct QueueKindsTests {
    @Test func kindByTheIDsShapeLowerCaseForPlaylistOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) kindByTheIDsShapeLowerCaseForPlaylistOnly") }

        #expect(QueueKinds.kind("i.AWPV1lNFrvvxql") == "L")
        #expect(QueueKinds.kind("i.AWPV1lNFrvvxql", playlistOnly: true) == "l")
        #expect(QueueKinds.kind("1440857781") == "C")
        #expect(QueueKinds.kind("1440857781", playlistOnly: true) == "c")
        #expect(QueueKinds.kind("123456789") == "C")
        #expect(QueueKinds.kind("pl.u-abc") == "O")
        #expect(QueueKinds.kind("pl.u-abc", playlistOnly: true) == "o")
        #expect(QueueKinds.kind("") == "O")
        #expect(QueueKinds.kind(nil) == "-")
        #expect(QueueKinds.kind(nil, playlistOnly: true) == "-")
    }

    /// Build 109: the playlist-only songs carried 4-digit IDs (3161, 3257), not catalog IDs
    /// (9-10 digits). "S" (short) keeps them apart from "C" (catalog length, 9 digits or more).
    @Test func shortDigitIDsAreNotCatalogLength() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) shortDigitIDsAreNotCatalogLength") }

        #expect(QueueKinds.kind("3161") == "S")
        #expect(QueueKinds.kind("3257", playlistOnly: true) == "s")
        #expect(QueueKinds.kind("12345678") == "S")
        #expect(QueueKinds.kind("1") == "S")
    }

    @Test func lineHasLettersInQueueOrderAndCounts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) lineHasLettersInQueueOrderAndCounts") }

        let kinds = [QueueKinds.kind("i.a", playlistOnly: true), QueueKinds.kind("i.b"), QueueKinds.kind("123", playlistOnly: true),
                     QueueKinds.kind("x.y", playlistOnly: true), QueueKinds.kind(nil), QueueKinds.kind("1440857781", playlistOnly: true)]
        #expect(QueueKinds.line(kinds)
            == "lLso-c (in Songs: L 1, C 0, S 0, O 0; playlist only: l 1, c 1, s 1, o 1; no song 1)")
        #expect(QueueKinds.line([]) == "none (in Songs: L 0, C 0, S 0, O 0; playlist only: l 0, c 0, s 0, o 0; no song 0)")
    }

    @Test func longQueueShowsTheFirstLettersAndCountsAll() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) longQueueShowsTheFirstLettersAndCountsAll") }

        let kinds: [Character] = Array(repeating: "L", count: 50) + Array(repeating: "l", count: 10)
        #expect(QueueKinds.line(kinds)
            == String(repeating: "L", count: QueueKinds.shown) + "+20 (in Songs: L 50, C 0, S 0, O 0; playlist only: l 10, c 0, s 0, o 0; no song 0)")
    }

    @Test func oursCountsEntriesWithAnAddedID() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) oursCountsEntriesWithAnAddedID") }

        #expect(QueueKinds.ours(["i.a", "123", nil, "i.z"], added: ["i.a", "i.b", "123"]) == "2 of 3 with an ID we added")
        #expect(QueueKinds.ours([], added: []) == "0 of 0 with an ID we added")
    }

    /// Entries that match a song of this load's list by its keys (ID, catalog ID, ISRC, then
    /// title with artist), whatever ID MusicKit gave them.
    @Test func matchedCountsEntriesThatMatchOurSongsByKeys() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) matchedCountsEntriesThatMatchOurSongsByKeys") }

        #expect(QueueKinds.matched(24, of: 26) == "24 of 26 match a song of this list by keys")
        #expect(QueueKinds.matched(0, of: 0) == "0 of 0 match a song of this list by keys")
    }
}
