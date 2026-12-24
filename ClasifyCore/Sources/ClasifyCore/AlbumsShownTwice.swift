/// #1353 (log only, CTO GO 07:44 JST 12-25): the album entries that show more than once with the
/// same title and artist, so the play log tells which path made them. Counts only, no names or IDs.
public struct AlbumsShownTwice: Equatable, Sendable {
    /// Titles (title and shown artist, case and accents aside) that show as more than one entry.
    public var titles = 0
    /// Of those: only outside albums of the All list, split by their cover pictures (CLA-333).
    public var byPictures = 0
    /// Of those: an outside entry holds a Favorite Songs song that the All list does not have (#1346).
    public var withFavorites = 0
    /// Of those: a library album (joined or not, CLA-340) and an outside album.
    public var libraryAndOutside = 0

    public var line: String {
        "albums shown twice: \(titles) titles with the same artist; \(byPictures) by two pictures in the All list, "
            + "\(withFavorites) with a Favorite Songs-only song, \(libraryAndOutside) library and outside"
    }
}

extension AppState {
    /// #1353 (log only): the counts of `AlbumsShownTwice` in `albums`. A title with only
    /// library entries counts in `titles` alone.
    public var albumsShownTwice: AlbumsShownTwice {
        var groups: [String: [Album]] = [:]
        for album in albums { groups[Album.joinKey(album.name, album.artist ?? ""), default: []].append(album) }
        var counts = AlbumsShownTwice()
        let twice = groups.values.filter { $0.count > 1 }
        guard !twice.isEmpty else { return counts }
        let library = Set(libraryByAlbum.keys)
        let joined = Set(libraryJoins.values.map(\.outside))
        let inAll = Set(allTracks(in: Playlist.allSongsID).map(\.id))
        let outside = outsideByAlbum
        for entries in twice {
            counts.titles += 1
            let own = entries.filter { library.contains($0.id) || joined.contains($0.id) }
            if !own.isEmpty {
                if own.count < entries.count { counts.libraryAndOutside += 1 }
            } else if entries.contains(where: { (outside[$0.id] ?? []).contains { !inAll.contains($0.id) } }) {
                counts.withFavorites += 1
            } else {
                counts.byPictures += 1
            }
        }
        return counts
    }
}

/// #1353 (log only): one line each time the counts change, once the album lists are read
/// (with the All list where the albums show it, `albumsHaveAll`). Read only when an input of
/// the album lists changed (`albumListsGeneration`).
public struct AlbumsShownTwiceLog: Sendable {
    private var generation: Int?
    private var last: AlbumsShownTwice?

    public init() {}

    public mutating func line(for state: AppState) -> String? {
        guard state.loadedTracks.contains(state.albumsList),
              !state.albumsHaveAll || state.loadedTracks.contains(Playlist.allSongsID),
              state.albumListsGeneration != generation else { return nil }
        generation = state.albumListsGeneration
        let counts = state.albumsShownTwice
        guard counts != last else { return nil }
        last = counts
        return counts.line
    }
}
