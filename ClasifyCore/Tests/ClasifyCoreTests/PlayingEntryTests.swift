import Testing

@testable import ClasifyCore

/// CLA-302: the library add takes the song of the playing entry by the poll's match, even when
/// the entry's song carries another ID than our track ID (build 81: track 2888).
struct PlayingEntryTests {
    let track = "applemusic:song:2888"

    /// The queued list's row: our store ID, with its own and its catalog ID, its ISRC and its name.
    var list: [(id: String, keys: SongKeys)] {
        [(id: "applemusic:song:1", keys: SongKeys(ids: ["1"], title: "Other", artist: "Band")),
         (id: track, keys: SongKeys(ids: ["2888", "1440001"], isrc: "USAB1", title: "Up On Cripple Creek", artist: "The Band"))]
    }

    @Test func anEntryWithAnotherSongIDIsKeptForOurTrack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEntryWithAnotherSongIDIsKeptForOurTrack") }

        // The entry's song has a catalog ID, not 2888: the match still names our track.
        let entryKeys = SongKeys(ids: ["1440001"], isrc: "USAB1", title: "Up On Cripple Creek", artist: "The Band")
        let id = QueueMatch(list).id(for: entryKeys)
        #expect(id == track)
        var playing = PlayingEntry<String>()
        playing.see(entry: "e1", item: "catalog song 1440001", track: id)
        #expect(playing.item(for: track) == "catalog song 1440001")
        #expect(playing.item(for: "applemusic:song:1") == nil)
        // By the ISRC alone, too.
        #expect(QueueMatch(list).id(for: SongKeys(ids: ["9"], isrc: "USAB1", title: "x", artist: "y")) == track)
    }

    @Test func aNewEntryReplacesOrClearsTheSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNewEntryReplacesOrClearsTheSong") }

        var playing = PlayingEntry<String>()
        playing.see(entry: "e1", item: "song A", track: track)
        // The next entry is not ours (no match): nothing is kept, so a hold can't add song A.
        playing.see(entry: "e2", item: "song B", track: nil)
        #expect(playing.item(for: track) == nil)
        playing.see(entry: "e3", item: "song C", track: "applemusic:song:1")
        #expect(playing.item(for: track) == nil && playing.item(for: "applemusic:song:1") == "song C")
        playing.see(entry: nil, item: nil, track: nil)  // no entry
        #expect(playing.item(for: "applemusic:song:1") == nil)
    }
}
