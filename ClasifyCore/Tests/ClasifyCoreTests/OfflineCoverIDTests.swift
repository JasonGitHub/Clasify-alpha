import Testing
@testable import ClasifyCore

/// CLA-367 (Jason, build 119 in Airplane Mode: Cover Flow covers gone, though loaded before):
/// a library song's cover ID often comes from a catalog read (`AppleMusicReads.catalogCovers`).
/// Offline that read fails, so a reread brings the same songs with no cover ID, and the album
/// loses its cover although its picture is on disk. A reread with no cover ID keeps the one the
/// song had.
@Suite struct OfflineCoverIDTests {
    static let album = Album(id: "applemusic:album:a", name: "A", artist: "x")
    static let other = Album(id: "applemusic:album:b", name: "B", artist: "y")
    static let songs: [Track] = [
        Track(id: "a1", title: "a1", artist: "x", duration: 100, coverID: "c-a", album: album, number: 1),
        Track(id: "a2", title: "a2", artist: "x", duration: 100, coverID: "c-a", album: album, number: 2),
        Track(id: "b1", title: "b1", artist: "y", duration: 100, coverID: "c-b", album: other, number: 1),
    ]
    /// The same songs, read with no network: no cover IDs.
    static let offline = songs.map { var t = $0; t.coverID = nil; t.largeCoverID = nil; return t }

    func albumsRead() -> AppState {
        var s = mainMenu()
        send(&s, .libraryWords(.appleMusic))
        send(&s, .wheel(3), .select, .tracksLoaded(token: 1, playlist: Playlist.libraryID, tracks: Self.songs))
        return s
    }

    @Test func anOfflineRereadKeepsTheAlbumCovers() {
        var s = albumsRead()
        #expect(s.albumCovers == [Self.album.id: "c-a", Self.other.id: "c-b"])
        s.refreshing = [Playlist.libraryID]
        send(&s, .tracksRefreshed(playlist: Playlist.libraryID, tracks: Self.offline))
        #expect(s.albumCovers == [Self.album.id: "c-a", Self.other.id: "c-b"])
        #expect(s.tracks(in: Playlist.libraryID).compactMap(\.coverID) == ["c-a", "c-a", "c-b"])
    }

    @Test func aRereadWithANewCoverIDTakesIt() {
        var s = albumsRead()
        s.refreshing = [Playlist.libraryID]
        let changed = Self.songs.map { var t = $0; if t.id == "b1" { t.coverID = "c-b2" }; return t }
        send(&s, .tracksRefreshed(playlist: Playlist.libraryID, tracks: changed))
        #expect(s.albumCovers[Self.other.id] == "c-b2")
    }
}
