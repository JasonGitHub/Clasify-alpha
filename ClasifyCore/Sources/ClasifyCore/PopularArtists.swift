/// CLA-259: with the Artists setting Popular (Apple Music), an artist opens as its popular songs
/// from the catalog. That list has its own ID: the artist's row ID after a separator, under the
/// Apple Music artist prefix, so it reads as an artist everywhere (`isArtistID`, `isHidden`).
/// A store ID never has the separator, and an outside artist's ID uses another one.
extension Playlist {
    private static let popularArtistPrefix = "applemusic:artist:\u{1E}"
    /// The ID of the popular songs list of the artist row `artistID`.
    public static func popularArtistID(_ artistID: String) -> String { popularArtistPrefix + artistID }
    /// The artist row ID in a `popularArtistID`, else nil.
    public static func popularArtistBase(_ id: String) -> String? {
        id.hasPrefix(popularArtistPrefix) ? String(id.dropFirst(popularArtistPrefix.count)) : nil
    }
}
