import Foundation

/// CLA-301: the Mac's library songs have no catalog ID in their play parameters and often no
/// ISRC, so the whole album of a playlist song and an artist's popular songs ask the catalog
/// search as a last step. Only a found song that is the same song counts, never the first
/// result as is.
public enum CatalogSearchMatch {
    /// A catalog search result, in plain values.
    public struct Found: Equatable, Sendable {
        public var title: String
        public var artist: String
        public var album: String?
        public init(title: String, artist: String, album: String?) {
            self.title = title; self.artist = artist; self.album = album
        }
    }

    /// The indexes of the results that are the same song as `title` by `artist`: the same title
    /// (case aside) and the same artist (case and accents aside, `Playlist.isOutsideArtist`).
    /// With `album`, also the same album title (case aside), as the ISRC step compares it.
    public static func same(title: String, artist: String, album: String? = nil, in found: [Found]) -> [Int] {
        let title = title.lowercased(), album = album?.lowercased()
        return found.indices.filter { i in
            let f = found[i]
            guard f.title.lowercased() == title, Playlist.isOutsideArtist(artist, f.artist) else { return false }
            return album == nil || f.album?.lowercased() == album
        }
    }

    /// The search words for a song: its title and artist.
    public static func term(title: String, artist: String) -> String {
        [title, artist].filter { !$0.isEmpty }.joined(separator: " ")
    }
}
