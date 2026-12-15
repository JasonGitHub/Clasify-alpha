/// CLA-320 (build 101): the catalog songs that an outside album's catalog read already gave in
/// this session, by their catalog ID. The library add of a song played from such an album finds
/// its catalog song here, so it needs no catalog check before the toast (that check took 4.6 s in
/// build 101). Only songs from a catalog read that ended well are kept, never a playlist's own
/// songs, and only the same ID matches. Memory only; log out clears it.
public struct KnownCatalogSongs<Item> {
    private var items: [String: Item] = [:]

    public init() {}

    /// Keeps `songs`, from a catalog read that ended well, by their catalog ID `id`.
    public mutating func keep(_ songs: [Item], id: (Item) -> String) {
        for song in songs { items[id(song)] = song }
    }

    /// The kept catalog song with ID `id`, else nil. A pure memory read.
    public func song(_ id: String) -> Item? {
        items[id]
    }

    public mutating func forgetAll() { items = [:] }
}

extension KnownCatalogSongs: Sendable where Item: Sendable {}
