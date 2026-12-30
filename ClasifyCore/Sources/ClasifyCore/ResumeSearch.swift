/// CLA-438: the search for the last run's song (`Library.resumeSong`), one song read alone. The
/// Apple Music library gives it its reads, so the order of them tests on Linux. One per search.
@MainActor
public final class ResumeSearch<Song: Sendable> {
    /// The song by its ID, on the device, then in the catalog (the network).
    let library: @MainActor () async throws -> Song?
    let catalog: @MainActor () async throws -> Song?
    /// The playlists that can hold the song, by ID, with no wait for their covers.
    let playlists: @MainActor () async -> [String]
    /// The song in the songs of a playlist, or nil. Also nil for a song whose cover is not known yet:
    /// it goes the way it went before (the catalog, then its whole list), so it never shows sooner
    /// with an empty cover.
    let inPlaylist: @MainActor (String) async -> Song?
    /// The song in the playlist reads that are kept already, asked when there is no playlist to search.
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

    /// The phone's own library first: it answers at once. Then the catalog and the playlists beside
    /// each other, and the first song found wins. No step waits for a cover.
    public func find() async -> Answer {
        var failed = false
        do { if let song = try await library() { return .byID(song) } } catch { failed = true }
        let (parts, out) = AsyncStream.makeStream(of: Part.self)
        let ask = Task<Void, Never> {
            do { out.yield(.catalog(try await catalog(), failed: false)) } catch { out.yield(.catalog(nil, failed: true)) }
        }
        let look = Task<Void, Never> { out.yield(.playlists(await searchPlaylists())) }
        defer { ask.cancel(); look.cancel() }
        var left = 2
        for await part in parts {
            switch part {
            case .catalog(let song?, _): return .byID(song)
            case .playlists(let song?): return .inPlaylist(song)
            case .catalog(nil, let error): failed = failed || error
            case .playlists(nil): break
            }
            left -= 1
            if left == 0 { break }
        }
        if asked == 0, let song = await kept() { return .inPlaylist(song) }
        return .none(failed: failed)
    }

    private enum Part: Sendable {
        case catalog(Song?, failed: Bool), playlists(Song?)
    }

    /// At most this many playlists at a time, as the merged Songs list reads them.
    static var atOnce: Int { 4 }

    /// The song from the first playlist that has it; the playlists after it are not read here.
    private func searchPlaylists() async -> Song? {
        let lists = await playlists()
        guard !lists.isEmpty else { return nil }
        let (songs, out) = AsyncStream.makeStream(of: Song?.self)
        let readers = (0..<min(Self.atOnce, lists.count)).map { _ in
            Task<Void, Never> {
                while !Task.isCancelled, asked < lists.count {
                    asked += 1
                    if let song = await inPlaylist(lists[asked - 1]) {
                        out.yield(song)
                        return
                    }
                }
                out.yield(nil)
            }
        }
        defer { readers.forEach { $0.cancel() } }
        var left = readers.count
        for await song in songs {
            if let song { return song }
            left -= 1
            if left == 0 { break }
        }
        return nil
    }
}
