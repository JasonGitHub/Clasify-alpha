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
    /// Way A PR 3: bumped by `forgetAll()`, so a copy from before it joins nothing (`take`).
    private var generation = 0
    /// CTO on #1095: set (empty) on a copy made for a build off the main thread. The songs that got
    /// no picture in this read: they took the key of the copy, which another build may have
    /// fixed since (`take` gives the live key back).
    public var fellBack: Set<String>?

    public init() {}

    /// The key after `applemusic:album:` of song `song` (`OutsideAlbum.key`): its own picture,
    /// else its catalog picture when `catalogExact`, else the key it got before in this run,
    /// else its title and artist line.
    public mutating func key(song: String, title: String, artist: String, own: String?, catalog: String?,
                             catalogExact: Bool) -> String {
        let exact = catalogExact ? catalog : nil
        guard let cover = OutsideAlbum.picture(own) != nil ? own : OutsideAlbum.picture(exact) != nil ? exact : nil else {
            fellBack?.insert(song)
            return fixed[song] ?? OutsideAlbum.key(title: title, artist: artist, cover: nil)
        }
        let key = OutsideAlbum.key(title: title, artist: artist, cover: cover)
        fixed[song] = key
        return key
    }

    public mutating func forgetAll() {
        fixed = [:]
        generation += 1
    }

    /// Way A PR 3: songs are made off the main thread on a copy (`base`) of these keys. The keys
    /// that the copy fixed since (`newer`) join these; a key fixed here meanwhile by another
    /// build stays. Nothing joins after a `forgetAll()` (a log out) since `base` was copied.
    /// Returns, by song, the live key of each song of `newer.fellBack` whose key here differs
    /// from the one the copy gave it: the key a serial make would have given (CTO on #1095).
    @discardableResult
    public mutating func take(_ newer: OutsideAlbumKeys, since base: OutsideAlbumKeys) -> [String: String] {
        guard base.generation == generation else { return [:] }
        // Only where the copy changed the key and no other build changed it here (Codex on #1095).
        for (song, key) in newer.fixed where base.fixed[song] != key && fixed[song] == base.fixed[song] { fixed[song] = key }
        var fixes: [String: String] = [:]
        for song in newer.fellBack ?? [] {
            if let live = fixed[song], live != newer.fixed[song] { fixes[song] = live }
        }
        return fixes
    }
}
