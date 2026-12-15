/// CLA-340 / CLA-322 (Jason's OK 21:17 JST 12-15: "keep the WHOLE album, do not shrink it to the
/// owned songs"): a library album that is also an album of playlist songs (an outside album,
/// CLA-250) shows once, as the outside album, with all its songs. Before this, the playlist songs
/// that matched the library album by title and artist were dropped (the album shrank to the owned
/// songs), and those that did not match showed as a second entry ("F1": one entry with 1 song,
/// one with the rest).
///
/// The join: the same title (case and accents aside) and the same cover picture, as one release
/// is one title and one picture (CLA-333); else, as before, the same title and the artist of one
/// of the library album's songs or its album artist. The joined entry keeps the outside album's
/// ID, so a hold-Center add (the song moves into the library, the playlist keeps its copy)
/// moves nothing on screen.
public enum LibraryJoin {
    public struct Join: Equatable, Sendable {
        /// The outside album's ID that the library album shows as.
        public var outside: String
        /// Joined by the cover picture (else by the artist line).
        public var byPicture: Bool

        public init(outside: String, byPicture: Bool) {
            self.outside = outside
            self.byPicture = byPicture
        }
    }

    /// The library albums of `library` (their songs) that join an outside album of `outside`
    /// (the All list's songs that are not in a library album), by library album ID.
    public static func joins(library: [Track], outside: [Track]) -> [String: Join] {
        let mark = OutsideAlbum.separator + OutsideAlbum.pictureMark
        var byPicture: [String: String] = [:], byArtist: [String: String] = [:]
        for track in outside {
            guard let album = track.album else { continue }
            if let cut = album.id.range(of: mark) {
                let key = Album.SortKey(album.name).name + mark + album.id[cut.upperBound...]
                if byPicture[key] == nil { byPicture[key] = album.id }
            }
            let key = Album.joinKey(album.name, track.artist)
            if byArtist[key] == nil { byArtist[key] = album.id }
        }
        var order: [String] = [], names: [String: String] = [:], pictures: [String: String] = [:], lines: [String: [String]] = [:]
        for track in library {
            guard let album = track.album else { continue }
            if names[album.id] == nil { order.append(album.id); names[album.id] = album.name }
            if pictures[album.id] == nil, let picture = OutsideAlbum.picture(track.coverID) { pictures[album.id] = picture }
            lines[album.id, default: []].append(Album.joinKey(album.name, track.artist))
            if let artist = album.artist { lines[album.id, default: []].append(Album.joinKey(album.name, artist)) }
        }
        var joins: [String: Join] = [:]
        for id in order {
            if let picture = pictures[id], let found = byPicture[Album.SortKey(names[id] ?? "").name + mark + picture] {
                joins[id] = Join(outside: found, byPicture: true)
            } else if let found = (lines[id] ?? []).lazy.compactMap({ byArtist[$0] }).first {
                joins[id] = Join(outside: found, byPicture: false)
            }
        }
        return joins
    }

    /// For a saved outside album ID whose playlist songs left the playlists: the library album of
    /// `library` with the same title and cover picture, or nil.
    public static func libraryAlbum(forOutside id: String, in library: [Track]) -> String? {
        // The title part whole, with the key `joins` uses (CTO on #917: not the tail of a longer
        // title), and the same picture.
        let mark = OutsideAlbum.separator + OutsideAlbum.pictureMark
        guard let cut = id.range(of: mark) else { return nil }
        let head = id[..<cut.lowerBound]
        let title = head.hasPrefix(applePrefix) ? head.dropFirst(applePrefix.count) : head
        let key = Album.SortKey(String(title)).name, picture = String(id[cut.upperBound...])
        for track in library {
            guard let album = track.album, OutsideAlbum.picture(track.coverID) == picture,
                  Album.SortKey(album.name).name == key else { continue }
            return album.id
        }
        return nil
    }

    /// The album ID prefix of Apple Music (`AppleMusicID.albumPrefix`).
    private static let applePrefix = "applemusic:album:"

    /// Two copies of one song in one album (the library's and a playlist's): the same title
    /// (case and accents aside), the same disc, and the same track number when both have one.
    static func sameSong(_ a: Track, _ b: Track) -> Bool {
        Album.SortKey(a.title).name == Album.SortKey(b.title).name && (a.disc ?? 1) == (b.disc ?? 1)
            && (a.number == nil || b.number == nil || a.number == b.number)
    }

    /// The play log line, counts only (no names, no IDs): of the library albums in `all` (the
    /// All list: the library's songs, keyed by library album ID, and the playlist songs, keyed by
    /// title and picture or artist line), how many join an outside album by picture, by artist
    /// line, and how many join none.
    public static func countLine(_ all: [Track]) -> String {
        let library = all.filter { $0.album.map { !$0.id.contains(OutsideAlbum.separator) } ?? false }
        let outside = all.filter { $0.album?.id.contains(OutsideAlbum.separator) ?? false }
        let joins = joins(library: library, outside: outside)
        let albums = Set(library.compactMap { $0.album?.id }).count
        let byPicture = joins.values.filter(\.byPicture).count
        return "library albums: \(byPicture) joined by picture, \(joins.count - byPicture) by artist line, \(albums - joins.count) not joined"
    }
}
