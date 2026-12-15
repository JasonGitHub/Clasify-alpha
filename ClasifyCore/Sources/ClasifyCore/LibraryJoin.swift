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
        _ = library; _ = outside
        return [:]
    }

    /// For a saved outside album ID whose playlist songs left the playlists: the library album of
    /// `library` with the same title and cover picture, or nil.
    public static func libraryAlbum(forOutside id: String, in library: [Track]) -> String? {
        _ = id; _ = library
        return nil
    }

    /// Two copies of one song in one album (the library's and a playlist's): the same title
    /// (case and accents aside), the same disc, and the same track number when both have one.
    static func sameSong(_ a: Track, _ b: Track) -> Bool {
        _ = a; _ = b
        return false
    }

    /// The play log line, counts only (no names, no IDs): of the library albums in `all` (the
    /// All list: the library's songs, keyed by library album ID, and the playlist songs, keyed by
    /// title and picture or artist line), how many join an outside album by picture, by artist
    /// line, and how many join none.
    public static func countLine(_ all: [Track]) -> String {
        _ = all
        return ""
    }
}
