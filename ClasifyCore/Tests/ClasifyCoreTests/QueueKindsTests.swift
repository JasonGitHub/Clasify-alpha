import Testing
@testable import ClasifyCore

/// CLA-352 (log only): which kinds of song the player's queue holds, so the play log shows which
/// entries MusicKit keeps after a top-up.
@Suite struct QueueKindsTests {
    @Test func kindByPlaylistOnlyThenTheIDsShape() {
        #expect(QueueKinds.kind("i.AWPV1lNFrvvxql") == "L")
        #expect(QueueKinds.kind("i.AWPV1lNFrvvxql", playlistOnly: true) == "P")
        #expect(QueueKinds.kind("1440857781") == "C")
        #expect(QueueKinds.kind("pl.u-abc") == "O")
        #expect(QueueKinds.kind("") == "O")
        #expect(QueueKinds.kind(nil) == "-")
        #expect(QueueKinds.kind(nil, playlistOnly: true) == "-")
    }

    @Test func lineHasLettersInQueueOrderAndCounts() {
        let kinds = [QueueKinds.kind("i.a", playlistOnly: true), QueueKinds.kind("i.b"), QueueKinds.kind("123"),
                     QueueKinds.kind("x.y"), QueueKinds.kind(nil)]
        #expect(QueueKinds.line(kinds) == "PLCO- (playlist only 1, library 1, catalog 1, other 1, no song 1)")
        #expect(QueueKinds.line([]) == "none (playlist only 0, library 0, catalog 0, other 0, no song 0)")
    }

    @Test func longQueueShowsTheFirstLettersAndCountsAll() {
        let kinds: [Character] = Array(repeating: "L", count: 50) + Array(repeating: "P", count: 10)
        #expect(QueueKinds.line(kinds)
            == String(repeating: "L", count: QueueKinds.shown) + "+20 (playlist only 10, library 50, catalog 0, other 0, no song 0)")
    }
}
