/// CLA-438: the search for the last run's song (`Library.resumeSong`), one song read alone. The
/// Apple Music library gives it its reads, so the order of them tests on Linux. One per search.
@MainActor
public final class ResumeSearch<Song: Sendable> {
    /// The song by its ID, on the device, then in the catalog (the network).
    let library: @MainActor () async throws -> Song?
    let catalog: @MainActor () async throws -> Song?
    /// The playlists that can hold the song, by ID, with no wait for their covers.
    let playlists: @MainActor () async -> [String]
    /// The song in the songs of a playlist, or nil.
    let inPlaylist: @MainActor (String) async -> Song?
    /// The song in the playlist reads that are kept already.
    let kept: @MainActor () async -> Song?

    /// How many playlists were read for it (log only).
    public private(set) var asked = 0

    public enum Answer {
        case byID(Song), inPlaylist(Song)
        /// Only its whole list can tell now. `failed`: a read by ID failed, so it is not "gone".
        case none(failed: Bool)
    }

    public init(library: @escaping @MainActor () async throws -> Song?, catalog: @escaping @MainActor () async throws -> Song?,
                playlists: @escaping @MainActor () async -> [String], inPlaylist: @escaping @MainActor (String) async -> Song?,
                kept: @escaping @MainActor () async -> Song?) {
        self.library = library; self.catalog = catalog
        self.playlists = playlists; self.inPlaylist = inPlaylist; self.kept = kept
    }

    public func find() async -> Answer {
        var failed = false
        do { if let song = try await library() { return .byID(song) } } catch { failed = true }
        do { if let song = try await catalog() { return .byID(song) } } catch { failed = true }
        if let song = await kept() { return .inPlaylist(song) }
        return .none(failed: failed)
    }
}
