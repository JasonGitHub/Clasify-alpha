import ClasifyCore
// MusicKit's item types are not Sendable in the macOS 15 SDK. Clasify uses them only on the main actor.
@preconcurrency import MusicKit

/// The IDs that Clasify uses for Apple Music items in the store: "applemusic:song:<id>" and
/// "applemusic:playlist:<id>", with MusicKit's `MusicItemID` at the end. A Spotify ID never
/// starts with "applemusic:", so the two services can never mix.
enum AppleMusicID {
    static let songPrefix = "applemusic:song:"
    static let playlistPrefix = "applemusic:playlist:"
    /// A library album has its MusicKit ID after this prefix. A song's own album (in a playlist
    /// or "Favorite Songs") has its title and cover picture, or title and artist, instead
    /// (`AppleMusicReads.track`, `OutsideAlbum.key`).
    static let albumPrefix = "applemusic:album:"
    /// Between the title and the artist in a song's own album ID, which is not a library album
    /// (`AppleMusicReads.track`). A MusicKit album ID never has it.
    static let nameKeySeparator = ClasifyCore.OutsideAlbum.separator
    /// A library artist (card BN), with its MusicKit ID after the prefix (`Playlist.isArtistID`).
    static let artistPrefix = "applemusic:artist:"

    /// CLA-250: the album of an album ID made of a title and an artist (`nameKeySeparator`).
    /// CLA-333: or of a title and a cover picture (`OutsideAlbum.key`): no artist then; the
    /// store gives the line its songs share (`AppState.album`).
    static func outsideAlbum(_ id: String) -> ClasifyCore.Album {
        let parts = id.dropFirst(albumPrefix.count).split(separator: Character(nameKeySeparator), maxSplits: 1, omittingEmptySubsequences: false)
        let artist = parts.count > 1 && !ClasifyCore.OutsideAlbum.hasPicture(id) ? String(parts[1]) : nil
        return ClasifyCore.Album(id: id, name: parts.first.map(String.init) ?? "", artist: artist)
    }

    static func song(_ id: MusicItemID) -> String { songPrefix + id.rawValue }
    static func playlist(_ id: MusicItemID) -> String { playlistPrefix + id.rawValue }

    /// The MusicKit ID in a store ID with this prefix, or nil.
    static func itemID(_ id: String, prefix: String) -> MusicItemID? {
        guard id.hasPrefix(prefix), id.count > prefix.count else { return nil }
        return MusicItemID(String(id.dropFirst(prefix.count)))
    }
}
