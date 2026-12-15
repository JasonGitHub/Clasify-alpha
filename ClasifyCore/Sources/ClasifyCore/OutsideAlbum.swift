import Foundation

/// CLA-250, CLA-333: the album key of an Apple Music playlist song that is not in the library
/// (`AppleMusicReads.track`), and the artist line of such an album.
public enum OutsideAlbum {
    /// Between the album title and the rest of the key (`AppleMusicID.nameKeySeparator`).
    public static let separator = "\u{1F}"

    /// The key after `applemusic:album:`: the album title and the song's artist line.
    public static func key(title: String, artist: String, cover: String?) -> String {
        title + separator + artist
    }

    /// The cover picture's place on Apple's image server, without the host and the size.
    public static func picture(_ cover: String?) -> String? {
        nil
    }

    /// The artist line of an album whose songs carry `lines`, in album order.
    public static func artist(_ lines: [String]) -> String? {
        lines.first
    }
}
