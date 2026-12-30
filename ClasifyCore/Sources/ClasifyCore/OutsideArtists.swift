/// CLA-250 step E: with the Library setting All (Apple Music), Artists also lists the artists of
/// playlist songs that are not in the library. Such an artist's ID is its name after the
/// separator, under the Apple Music artist prefix; a store ID never has the separator.
extension Playlist {
    private static let outsideArtistPrefix = "applemusic:artist:\u{1F}"
    /// The ID of an artist that only playlist songs have.
    public static func outsideArtistID(_ name: String) -> String { outsideArtistPrefix + name }
    /// The name in an `outsideArtistID`, else nil.
    public static func outsideArtistName(_ id: String) -> String? {
        id.hasPrefix(outsideArtistPrefix) ? String(id.dropFirst(outsideArtistPrefix.count)) : nil
    }
    /// Whether a song of `artist` (its artist or album artist) belongs to the outside artist
    /// `name`: the same name, case and accents aside, as the Artists rows join them (Codex on #763).
    public static func isOutsideArtist(_ name: String, _ artist: String?) -> Bool {
        guard let artist else { return false }
        return Album.SortKey(artist).name == Album.SortKey(name).name
    }
}

extension AppState {
    /// The Artists rows: the library's artists, and with `albumsHaveAll` the artists of the All
    /// list's songs that the library has not (by name, case and accents aside), in name order.
    /// Only the library's until its artists are read, so no artist shows twice. Kept in
    /// `albumLists` until an input changes.
    public var artistRows: [Playlist] { albumLists.artistRows { makeArtistRows() } }

    private func makeArtistRows() -> [Playlist] {
        // CLA-447: a library artist with no name (a person's own file) gives no row.
        let artists = artists.filter { !$0.name.allSatisfy(\.isWhitespace) }
        guard albumsHaveAll, artistsLoaded, !outsideWaits else { return artists }
        let known = Set(artists.map { Album.SortKey($0.name).name })
        var seen: Set<String> = [], outside: [Playlist] = []
        for track in allTracks(in: Playlist.allSongsID) where !track.artist.isEmpty {  // CLA-365: rows filter offline later (`showsOffline`)
            let key = Album.SortKey(track.artist).name
            guard !known.contains(key), seen.insert(key).inserted else { continue }
            outside.append(Playlist(id: Playlist.outsideArtistID(track.artist), name: track.artist, tracks: []))
        }
        guard !outside.isEmpty else { return artists }
        return Playlist.byName(artists + outside, \.name)
    }

    /// The songs of an artist that only playlist songs have: the All list's songs whose artist
    /// or album artist has its name, in `Track.artistOrder`, as Apple Music's read gives them
    /// (`AppleMusicReads.outsideArtist`). Empty with "Library only" or for another ID.
    func outsideArtistSongs(_ id: String) -> [Track] {
        guard albumsHaveAll, let name = Playlist.outsideArtistName(id) else { return [] }
        return Track.artistOrder(allByArtist[Album.SortKey(name).name] ?? [])
    }

    /// The All list's songs by the name key of their artist and of their album artist (a song is
    /// under both when they differ), in the list's order. Kept in `albumLists`, so an outside
    /// artist's screen does not scan the All list each frame before its songs are read.
    private var allByArtist: [String: [Track]] {
        albumLists.allByArtist {
            var byName: [String: [Track]] = [:]
            for track in allTracks(in: Playlist.allSongsID) {  // CLA-365: stored into library lists (applyRefresh), never filtered
                let names = [track.artist, track.album?.artist].compactMap { $0 }.map { Album.SortKey($0).name }
                for name in Set(names) { byName[name, default: []].append(track) }
            }
            return byName
        }
    }
}
