import Testing
@testable import ClasifyCore

/// Probe for #1346 (CTO ask, not for merge): after a good Favorite Songs read, does a later read
/// that fails (nil) or comes back empty remove the albums of the Favorite Songs-only songs? And
/// what does the All list do in the same two cases?
@Suite struct FavoritesAlbumsReadAgainProbeTests {
    typealias F = FavoritesAlbumsTests
    let etudes = "Etudes / Soloist"

    /// The state with both lists read at 100, and a read again of `id` asked at 300 (old).
    func askedAgain(_ id: String) -> AppState {
        var s = F().state()
        s.top.sel = s.rows(for: s.top).firstIndex(of: .albums) ?? -1
        let fx = send(&s, .select, now: 300)
        #expect(fx.contains(.refreshTracks(playlist: id)), "\(fx)")
        return s
    }

    @Test func favoritesReadAgainFails() {
        var s = askedAgain(Playlist.likedSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.likedSongsID, tracks: nil), now: 301)
        print("probe favorites nil: etudes shown \(F().shown(s).contains(etudes)), favorites \(s.tracks(in: Playlist.likedSongsID).count)")
        #expect(F().shown(s).contains(etudes))
    }

    @Test func favoritesReadAgainEmpty() {
        var s = askedAgain(Playlist.likedSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.likedSongsID, tracks: []), now: 301)
        print("probe favorites empty: etudes shown \(F().shown(s).contains(etudes)), favorites \(s.tracks(in: Playlist.likedSongsID).count)")
        #expect(F().shown(s).contains(etudes))
    }

    @Test func allReadAgainFails() {
        var s = askedAgain(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: nil), now: 301)
        print("probe all nil: aja shown \(F().shown(s).contains("Aja / Steely Dan")), etudes \(F().shown(s).contains(etudes))")
        #expect(F().shown(s).contains("Aja / Steely Dan"))
    }

    @Test func allReadAgainEmpty() {
        var s = askedAgain(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: []), now: 301)
        print("probe all empty: aja shown \(F().shown(s).contains("Aja / Steely Dan")), etudes \(F().shown(s).contains(etudes))")
        #expect(F().shown(s).contains("Aja / Steely Dan"))
    }
}
