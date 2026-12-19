extension AppState {
    /// Repeat work: whether a playlist list read (`playlistsRefreshed`) differs from the
    /// playlists in the library now: another playlist, one gone, a new name or a new order.
    /// Songs are not part of the list read, so they do not count here.
    public func playlistListChanged(_ new: [Playlist]) -> Bool {
        let old = library.filter { !Playlist.isHidden($0.id) }
        return old.map(\.id) != new.map(\.id) || old.map(\.name) != new.map(\.name)
    }
}
