import Testing
@testable import ClasifyCore

/// CLA-352 (log only): which kinds of song the player's queue holds, so the play log shows which
/// entries MusicKit keeps after a top-up, and what ID the playlist-only songs carry.
@Suite struct QueueKindsTests {
    @Test func kindByTheIDsShapeLowerCaseForPlaylistOnly() {
        #expect(QueueKinds.kind("i.AWPV1lNFrvvxql") == "L")
        #expect(QueueKinds.kind("i.AWPV1lNFrvvxql", playlistOnly: true) == "l")
        #expect(QueueKinds.kind("1440857781") == "C")
        #expect(QueueKinds.kind("1440857781", playlistOnly: true) == "c")
        #expect(QueueKinds.kind("pl.u-abc") == "O")
        #expect(QueueKinds.kind("pl.u-abc", playlistOnly: true) == "o")
        #expect(QueueKinds.kind("") == "O")
        #expect(QueueKinds.kind(nil) == "-")
        #expect(QueueKinds.kind(nil, playlistOnly: true) == "-")
    }

    @Test func lineHasLettersInQueueOrderAndCounts() {
        let kinds = [QueueKinds.kind("i.a", playlistOnly: true), QueueKinds.kind("i.b"), QueueKinds.kind("123", playlistOnly: true),
                     QueueKinds.kind("x.y", playlistOnly: true), QueueKinds.kind(nil)]
        #expect(QueueKinds.line(kinds) == "lLco- (in Songs: L 1, C 0, O 0; playlist only: l 1, c 1, o 1; no song 1)")
        #expect(QueueKinds.line([]) == "none (in Songs: L 0, C 0, O 0; playlist only: l 0, c 0, o 0; no song 0)")
    }

    @Test func longQueueShowsTheFirstLettersAndCountsAll() {
        let kinds: [Character] = Array(repeating: "L", count: 50) + Array(repeating: "l", count: 10)
        #expect(QueueKinds.line(kinds)
            == String(repeating: "L", count: QueueKinds.shown) + "+20 (in Songs: L 50, C 0, O 0; playlist only: l 10, c 0, o 0; no song 0)")
    }

    @Test func oursCountsEntriesWithAnAddedID() {
        #expect(QueueKinds.ours(["i.a", "123", nil, "i.z"], added: ["i.a", "i.b", "123"]) == "2 of 3 with an ID we added")
        #expect(QueueKinds.ours([], added: []) == "0 of 0 with an ID we added")
    }
}
