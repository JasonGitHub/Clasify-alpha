import Testing
@testable import ClasifyCore

/// CLA-396 (Jason "ok" 01:27 JST 12-22; plan builder2/cla396/plan.md): a queue that started
/// online goes on offline with the downloaded songs of the same list only.
@Suite struct OfflineQueueTests {
    /// Eight rows: l0 ... l7. l2, l5 and l6 are downloaded (l6 by its catalog ID).
    static let rows: [(id: String, catalog: String?)] = (0..<8).map { ("applemusic:song:l\($0)", $0 == 6 ? "c6" : nil) }
    static let set = DownloadedSet(songs: ["applemusic:song:l2", "applemusic:song:l5", "applemusic:song:c6"])

    @Test func shuffleOffKeepsTheDownloadedSongsAfterThePlayingOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) shuffleOffKeepsTheDownloadedSongsAfterThePlayingOne") }

        // Picked at row 1, so the order is rows 1 to 7; row 3 plays now (not downloaded).
        let q = Self.set.offlineQueue(Self.rows, order: Array(1..<8), playing: 3, repeatAll: false)
        #expect(q.rows == [2, 3, 5, 6])  // list order; the playing row stays
        #expect(q.first == 1)  // row 3 is the new list's second row
        #expect(q.order == [1, 2, 3])  // l3, then l5 and l6: l2 was before it
    }

    @Test func theShuffleOrderIsKept() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theShuffleOrderIsKept") }

        let order = [4, 6, 0, 5, 2, 7, 1, 3]
        let q = Self.set.offlineQueue(Self.rows, order: order, playing: 0, repeatAll: false)
        #expect(q.rows == [0, 2, 5, 6])
        // After l0 in the old order: 5, 2 (6 came before it, so it is gone with Repeat off).
        #expect(q.order.map { q.rows[$0] } == [0, 5, 2])
        #expect(q.first == 0)
    }

    @Test func repeatAllWrapsOverTheDownloadedSongsOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) repeatAllWrapsOverTheDownloadedSongsOnly") }

        let order = Array(3..<8) + Array(0..<3)
        let q = Self.set.offlineQueue(Self.rows, order: order, playing: 5, repeatAll: true)
        #expect(q.order.map { q.rows[$0] } == [5, 6, 2])
        #expect(q.rows[q.first] == 5)
    }

    /// The set can come or change seconds after the phone went offline: the filter runs from
    /// the whole list each time, so a song downloaded since then comes in.
    @Test func aLaterSetIsAppliedToTheWholeList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLaterSetIsAppliedToTheWholeList") }

        let first = Self.set.offlineQueue(Self.rows, order: Array(0..<8), playing: 0, repeatAll: false)
        #expect(first.order.map { first.rows[$0] } == [0, 2, 5, 6])
        var more = Self.set
        more.songs.insert("applemusic:song:l7")
        let later = more.offlineQueue(Self.rows, order: Array(0..<8), playing: 2, repeatAll: false)
        #expect(later.order.map { later.rows[$0] } == [2, 5, 6, 7])
    }

    /// Codex on #1152: the filter uses the queue's order NOW. Loaded at row 3 with Repeat off
    /// (order rows 3 to 7), then Repeat All on (the reorder adds rows 0 to 2 after 7): going
    /// offline keeps l2, which came in with Repeat All. A Shuffle change keeps its new order.
    @Test func theFilterUsesTheOrderAfterAShuffleOrRepeatChange() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFilterUsesTheOrderAfterAShuffleOrRepeatChange") }

        let all = Array(0..<8)
        let repeatAll = DownloadedSet.wholeOrder(Array(3..<8) + Array(0..<3), rows: all, previous: Array(3..<8))
        #expect(repeatAll == Array(3..<8) + Array(0..<3))
        let q = Self.set.offlineQueue(Self.rows, order: repeatAll, playing: 4, repeatAll: true)
        #expect(q.order.map { q.rows[$0] } == [4, 5, 6, 2])
        // Already filtered (whole rows 2, 4, 5, 6), then Shuffle on: the order over the kept
        // songs, in whole-list rows, then the rows left out (Codex on #1152: a later set can
        // bring them in).
        let shuffled = DownloadedSet.wholeOrder([1, 3, 0, 2], rows: [2, 4, 5, 6], previous: repeatAll)
        #expect(shuffled == [4, 6, 2, 5, 3, 7, 0, 1])
        let again = Self.set.offlineQueue(Self.rows, order: shuffled, playing: 4, repeatAll: false)
        #expect(again.order.map { again.rows[$0] } == [4, 6, 2, 5])
        var more = Self.set
        more.songs.insert("applemusic:song:l7")
        let later = more.offlineQueue(Self.rows, order: shuffled, playing: 4, repeatAll: false)
        #expect(later.order.map { later.rows[$0] } == [4, 6, 2, 5, 7])
    }

    /// Codex on #1152: a list can hold a song twice. The playing row is the occurrence that
    /// plays (the player gives its row), so the songs before it are not queued again.
    @Test func aSongTwiceInTheListUsesThePlayingOccurrence() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongTwiceInTheListUsesThePlayingOccurrence") }

        let rows: [(id: String, catalog: String?)] = ["a", "b", "a", "c"].map { ("applemusic:song:\($0)", nil) }
        let set = DownloadedSet(songs: ["applemusic:song:a", "applemusic:song:b", "applemusic:song:c"])
        let q = set.offlineQueue(rows, order: [0, 1, 2, 3], playing: 2, repeatAll: false)
        #expect(q.order.map { q.rows[$0] } == [2, 3])
    }

    /// #1286 (Codex on #1153): the playing song is kept by its row, not by its ID. Rows
    /// [a, b, a, c], only b and c downloaded, row 0 plays: the a at row 2 is not downloaded, so it
    /// is not queued (it could not play offline).
    @Test func onlyThePlayingOccurrenceOfASongThatIsNotDownloadedIsKept() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePlayingOccurrenceOfASongThatIsNotDownloadedIsKept") }

        let rows: [(id: String, catalog: String?)] = ["a", "b", "a", "c"].map { ("applemusic:song:\($0)", nil) }
        let set = DownloadedSet(songs: ["applemusic:song:b", "applemusic:song:c"])
        let q = set.offlineQueue(rows, order: [0, 1, 2, 3], playing: 0, repeatAll: false)
        #expect(q.rows == [0, 1, 3])
        #expect(q.order.map { q.rows[$0] } == [0, 1, 3] && q.first == 0)
        // A load offline (picked by its ID) keeps the occurrence it starts from only: the first.
        #expect(set.queueRows(rows, picked: "applemusic:song:a") == [0, 1, 3])
    }

    /// #1286 (Codex on #1153): the offline skip at the last queued entry, while the order holds
    /// rows not queued yet, tops up first and goes on; it ends only when the whole order is in.
    @Test func theOfflineSkipTopsUpBeforeItEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theOfflineSkipTopsUpBeforeItEnds") }

        #expect(QueueOrder.offlineSkip(index: 3, entries: 10, queued: 10, count: 40) == .next)
        #expect(QueueOrder.offlineSkip(index: 9, entries: 10, queued: 10, count: 40) == .topUpFirst)
        #expect(QueueOrder.offlineSkip(index: 9, entries: 10, queued: 10, count: 10) == .end)
        #expect(QueueOrder.offlineSkip(index: 0, entries: 1, queued: 1, count: 1) == .end)
    }

    @Test func thePlayingSongAloneWhenNothingElseIsDownloaded() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlayingSongAloneWhenNothingElseIsDownloaded") }

        let q = DownloadedSet(songs: []).offlineQueue(Self.rows, order: Array(0..<8), playing: 4, repeatAll: true)
        #expect(q.rows == [4] && q.order == [0] && q.first == 0)
    }

    /// The queue ran out offline (none left): paused, with the built offline words. Online the
    /// end of the list shows nothing, as before.
    @Test func theEndOfTheDownloadedSongsSaysOffline() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theEndOfTheDownloadedSongsSaysOffline") }

        var s = playing(2)
        s.platform = .phone
        s.service = .appleMusic
        var online = s
        s.offlineSetting = true
        send(&s, .downloadedRead(DownloadedSet(songs: ["x"])))
        #expect(s.downloadedOnly && s.isPlaying)
        send(&s, .trackEnded(generation: s.playGen))
        #expect(!s.isPlaying && s.toast == "You’re offline right now")
        send(&online, .trackEnded(generation: online.playGen))
        #expect(!online.isPlaying && online.toast.isEmpty)
    }
}
