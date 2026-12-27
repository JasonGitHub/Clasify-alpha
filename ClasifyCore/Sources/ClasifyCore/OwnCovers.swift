/// #1453: on the iPhone, a library song with no cover from Apple's image server shows the picture
/// stored with the song (a person's own files). `CatalogCoverReader` runs this beside the catalog
/// read. Plain values and a `find` closure, so the tests need no music library.
///
/// The order: a server cover always wins. So `find` is asked only for songs that Apple answered
/// with none, and for songs with no key to ask Apple with. A song whose catalog read was skipped or
/// failed stays "unknown", so it keeps the cover it had (`Track.coverUnknown`).
public struct OwnCovers: Sendable {
    /// A library song with no server cover of its own: its library ID, and its `LibraryKey`.
    public struct Song: Equatable, Sendable {
        public let id: String, key: String
        public init(id: String, key: String) { self.id = id; self.key = key }
    }
    /// The persistent ID of the library item that has a picture, by song ID. A song with none is left out.
    public typealias Find = @MainActor @Sendable ([Song]) async -> [String: UInt64]

    /// The songs of the read with no server cover of their own, with a catalog key or not.
    public let songs: [Song]
    let find: Find
    public init(songs: [Song], find: @escaping Find) { self.songs = songs; self.find = find }
}
