/// CLA-333 (plan b): the album keys of the playlist songs that are not in the library, fixed for
/// the app run. Most of these songs on the iPhone have no cover picture of their own (a
/// `musicKit://` URL), so before this they were keyed by their artist line, and one release whose
/// songs credit different players showed as one album for each line (build 101: 499 of 584
/// outside albums). The catalog cover read gives them a picture: the key uses it when the cover
/// came from the song's own catalog entry (`catalogExact`: by its catalog ID, or an ISRC read of
/// the same album title), never another release of the recording.
///
/// A song that got a picture key keeps it for the run: a later read with no catalog cover (a
/// failed read) gives the same key, so its album ID never flips back. Memory only.
public struct OutsideAlbumKeys: Sendable {
    private var fixed: [String: String] = [:]

    public init() {}

    /// The key after `applemusic:album:` of song `song` (`OutsideAlbum.key`): its own picture,
    /// else its catalog picture when `catalogExact`, else the key it got before in this run,
    /// else its title and artist line.
    public mutating func key(song: String, title: String, artist: String, own: String?, catalog: String?,
                             catalogExact: Bool) -> String {
        let exact = catalogExact ? catalog : nil
        guard let cover = OutsideAlbum.picture(own) != nil ? own : OutsideAlbum.picture(exact) != nil ? exact : nil else {
            return fixed[song] ?? OutsideAlbum.key(title: title, artist: artist, cover: nil)
        }
        let key = OutsideAlbum.key(title: title, artist: artist, cover: cover)
        fixed[song] = key
        return key
    }

    public mutating func forgetAll() { fixed = [:] }
}
