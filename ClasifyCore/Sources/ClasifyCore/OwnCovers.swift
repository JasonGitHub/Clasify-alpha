/// #1453: on the iPhone, a library song with no cover from Apple's image server shows the picture
/// stored with the song (a person's own files). `CatalogCoverReader` runs this beside the catalog
/// read. Plain values and a `find` closure, so the tests need no music library.
///
/// The order: a server cover always wins. So `find` is asked only for songs that Apple answered
/// with none, and for songs with no key to ask Apple with. A song whose catalog read was skipped or
/// failed stays "unknown", so it keeps the cover it had (`Track.coverUnknown`).
public struct OwnCovers: Sendable {
    /// A library song with no server cover of its own: its library ID, and its `LibraryKey`.
    public struct Song: Equatable, Sendable {
        public let id: String, key: String
        public init(id: String, key: String) { self.id = id; self.key = key }
    }
    /// The persistent ID of the library item that has a picture, by song ID. A song with none is left out.
    public typealias Find = @MainActor @Sendable ([Song]) async -> [String: UInt64]

    /// The songs of the read with no server cover of their own, with a catalog key or not.
    public let songs: [Song]
    let find: Find
    public init(songs: [Song], find: @escaping Find) { self.songs = songs; self.find = find }

    /// The songs that the catalog is not asked for: with no key, so not in `asked`.
    func keyless(in asked: [CatalogCoverReader.Song]) -> [Song] {
        let keyed = Set(asked.map(\.id))
        return songs.filter { !keyed.contains($0.id) }
    }

    func covers(of songs: [Song]) async -> [String: CatalogCover] {
        songs.isEmpty ? [:] : await find(songs).mapValues { LibraryCover.covers(persistentID: $0) }
    }

    /// The catalog's whole answer with the own covers of the songs it has none for.
    func adding(to answer: CatalogCoverReader.Covers) async -> CatalogCoverReader.Covers {
        var all = answer
        let none = songs.filter { all.covers[$0.id] == nil && !all.unknown.contains($0.id) }
        all.covers.merge(await covers(of: none)) { server, _ in server }
        return all
    }

    /// The same when the songs with no key have theirs already (`keyless`): only the others are asked.
    func adding(to answer: CatalogCoverReader.Covers, keyless: [String: CatalogCover],
                in asked: [CatalogCoverReader.Song]) async -> CatalogCoverReader.Covers {
        let keyed = Set(asked.map(\.id))
        var all = await OwnCovers(songs: songs.filter { keyed.contains($0.id) }, find: find).adding(to: answer)
        all.covers.merge(keyless) { server, _ in server }
        return all
    }

    /// What is known when the names are given before every cover: a song whose own cover was not
    /// looked up yet is "unknown". `keyless` is nil while that look-up runs.
    func soFar(_ names: CatalogCoverReader.Covers, keyless: [String: CatalogCover]?,
               in asked: [CatalogCoverReader.Song]) -> CatalogCoverReader.Covers {
        var all = names
        all.covers.merge(keyless ?? [:]) { server, _ in server }
        let keyed = Set(asked.map(\.id))
        for song in songs where all.covers[song.id] == nil && (keyless == nil || keyed.contains(song.id)) {
            all.unknown.insert(song.id)
        }
        return all
    }
}

extension AppState {
    /// `tracks` without the own covers that must not show for their album: while the album has a
    /// server cover, or one of its songs may still get one in the library's first read. Of an
    /// album's own covers only the first stays, as each song has its own ID for the same picture.
    /// For the covers of albums and of the main menu; a song keeps its own cover on its screens.
    func withoutExtraOwnCovers(_ tracks: [Track]) -> [Track] {
        guard features.ownCovers, tracks.contains(where: { $0.coverID.map(LibraryCover.isOne) == true }) else { return tracks }
        let waits = coverReads.running.contains(albumsList)
        var taken: Set<String> = []
        for t in tracks {
            guard let album = t.album?.id else { continue }
            if let cover = t.coverID { if !LibraryCover.isOne(cover) { taken.insert(album) } }
            else if waits && t.coverUnknown { taken.insert(album) }
        }
        return tracks.filter { t in
            guard let cover = t.coverID, LibraryCover.isOne(cover), let album = t.album?.id else { return true }
            return taken.insert(album).inserted
        }
    }
}
