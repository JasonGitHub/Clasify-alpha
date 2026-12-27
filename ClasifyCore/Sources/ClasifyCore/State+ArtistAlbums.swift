/// CLA-406: an artist's albums on the iPhone (`Screen.artistAlbums`), from the lists in memory.
extension Screen {
    /// The artist of `artistAlbums`, else nil.
    public var artistOfAlbums: String? {
        if case .artistAlbums(let id) = self { id } else { nil }
    }
}

extension AppState {
    /// The albums of the songs that artist `id`'s song list shows, in the order of `albums` and
    /// with its names: a filter of that list, so the Library setting and Offline Mode count here
    /// as they do there. Nil while they are not known: before the library list (`albumsList`) is
    /// read, for a playlist-only artist too. Its albums can join a library album, so before that
    /// read their IDs could still change under the selection.
    public func artistAlbums(_ id: String) -> [Album]? {
        guard loadedTracks.contains(albumsList) else { return nil }
        if Playlist.outsideArtistName(id) != nil {
            guard albumsHaveAll, loadedTracks.contains(Playlist.allSongsID), !outsideWaits else { return nil }
        } else {
            guard artistsLoaded, artists.contains(where: { $0.id == id }) else { return nil }
        }
        return albumLists.artistAlbums(id) { makeArtistAlbums(id) }
    }

    private func makeArtistAlbums(_ id: String) -> [Album] {
        let ids = Set(artistAlbumSongs(id).compactMap(shownAlbumIDs).flatMap { $0 })
        return albums.filter { ids.contains($0.id) }
    }

    /// The artist's songs. For a library artist, the library's songs with its name as the song's
    /// artist or as the album's artist: the rule of `AppleMusicReads.order(of:in:)`, which makes
    /// the song list. Not the album's artist alone: that misses the albums the artist only sings on.
    private func artistAlbumSongs(_ id: String) -> [Track] {
        if Playlist.outsideArtistName(id) != nil { return tracks(in: id) }
        guard let name = artists.first(where: { $0.id == id })?.name else { return [] }
        return tracks(in: albumsList).filter { $0.artist == name || $0.album?.artist == name }
    }

    /// The IDs under which `albums` can show this song's album: its own, the library album it
    /// joins by name and artist (CLA-257), and the outside album that a library album shows as
    /// (CLA-340). Only one of them is in `albums`.
    private func shownAlbumIDs(_ song: Track) -> [String]? {
        guard let album = song.album else { return nil }
        let own = libraryByAlbum[album.id] != nil ? album.id : nameArtistJoins[Album.joinKey(album.name, song.artist)]
        return [album.id, own, own.flatMap { libraryJoins[$0]?.outside }].compactMap { $0 }
    }
}
