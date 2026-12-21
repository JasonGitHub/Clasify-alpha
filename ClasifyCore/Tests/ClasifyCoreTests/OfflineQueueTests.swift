import Testing
@testable import ClasifyCore

/// CLA-396 (Jason "ok" 01:27 JST 12-22; plan builder2/cla396/plan.md): a queue that started
/// online goes on offline with the downloaded songs of the same list only.
@Suite struct OfflineQueueTests {
    /// Eight rows: l0 ... l7. l2, l5 and l6 are downloaded (l6 by its catalog ID).
    static let rows: [(id: String, catalog: String?)] = (0..<8).map { ("applemusic:song:l\($0)", $0 == 6 ? "c6" : nil) }
    static let set = DownloadedSet(songs: ["applemusic:song:l2", "applemusic:song:l5", "applemusic:song:c6"])

    @Test func shuffleOffKeepsTheDownloadedSongsAfterThePlayingOne() {
        // Picked at row 1, so the order is rows 1 to 7; row 3 plays now (not downloaded).
        let q = Self.set.offlineQueue(Self.rows, order: Array(1..<8), playing: 3, repeatAll: false)
        #expect(q.rows == [2, 3, 5, 6])  // list order; the playing row stays
        #expect(q.first == 1)  // row 3 is the new list's second row
        #expect(q.order == [1, 2, 3])  // l3, then l5 and l6: l2 was before it
    }

    @Test func theShuffleOrderIsKept() {
        let order = [4, 6, 0, 5, 2, 7, 1, 3]
        let q = Self.set.offlineQueue(Self.rows, order: order, playing: 0, repeatAll: false)
        #expect(q.rows == [0, 2, 5, 6])
        // After l0 in the old order: 5, 2 (6 came before it, so it is gone with Repeat off).
        #expect(q.order.map { q.rows[$0] } == [0, 5, 2])
        #expect(q.first == 0)
    }

    @Test func repeatAllWrapsOverTheDownloadedSongsOnly() {
        let order = Array(3..<8) + Array(0..<3)
        let q = Self.set.offlineQueue(Self.rows, order: order, playing: 5, repeatAll: true)
        #expect(q.order.map { q.rows[$0] } == [5, 6, 2])
        #expect(q.rows[q.first] == 5)
    }

    /// The set can come or change seconds after the phone went offline: the filter runs from
    /// the whole list each time, so a song downloaded since then comes in.
    @Test func aLaterSetIsAppliedToTheWholeList() {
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
        let ids = Self.rows.map(\.id)
        let repeatAll = DownloadedSet.wholeOrder(Array(3..<8) + Array(0..<3), ids: ids, whole: ids)
        #expect(repeatAll == Array(3..<8) + Array(0..<3))
        let q = Self.set.offlineQueue(Self.rows, order: repeatAll, playing: 4, repeatAll: true)
        #expect(q.order.map { q.rows[$0] } == [4, 5, 6, 2])
        // Already filtered (rows 2, 4, 5, 6), then Shuffle on: the order over the kept songs,
        // back in whole-list rows.
        let kept = [2, 4, 5, 6].map { ids[$0] }
        let shuffled = DownloadedSet.wholeOrder([1, 3, 0, 2], ids: kept, whole: ids)
        #expect(shuffled == [4, 6, 2, 5])
        let again = Self.set.offlineQueue(Self.rows, order: shuffled, playing: 4, repeatAll: false)
        #expect(again.order.map { again.rows[$0] } == [4, 6, 2, 5])
    }

    @Test func thePlayingSongAloneWhenNothingElseIsDownloaded() {
        let q = DownloadedSet(songs: []).offlineQueue(Self.rows, order: Array(0..<8), playing: 4, repeatAll: true)
        #expect(q.rows == [4] && q.order == [0] && q.first == 0)
    }

    /// The queue ran out offline (none left): paused, with the built offline words. Online the
    /// end of the list shows nothing, as before.
    @Test func theEndOfTheDownloadedSongsSaysOffline() {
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
