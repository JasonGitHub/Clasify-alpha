/// CLA-313: the songs that the iPhone's library add added in this session, by our track ID and
/// by catalog ID. The library list that the add checks is read once a session and is not read
/// again when the library changes, so a song added seconds before is not in it yet (build 87:
/// the same song added four times). A song here is "already in". Log out clears it; a library
/// reread does not, because the library can lag behind the add.
public struct AddedThisSession: Sendable, Equatable {
    private var ids: Set<String> = []

    public init() {}

    /// Keeps the song after `MusicLibrary.add` returned.
    public mutating func add(track: String, catalog: String?) {
        ids.insert(track)
        if let catalog { ids.insert(catalog) }
    }

    /// True when the song with our track ID `track`, or with catalog ID `catalog`, was added.
    public func contains(track: String, catalog: String?) -> Bool {
        ids.contains(track) || catalog.map { ids.contains($0) } == true
    }

    public mutating func clear() { ids = [] }
}
