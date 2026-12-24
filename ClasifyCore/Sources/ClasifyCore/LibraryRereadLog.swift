/// CLA-381 (log only): what one library change reread costs and whether it found a change.
/// `.libraryStale` (the iPhone's library change notice, CLA-274) starts quiet reads of the lists
/// that are read: the playlist list, the list on screen, Cover Flow's All list. When the last of
/// them is in, one play log line: the reads, the counts before -> after, changed yes / no, and
/// the time since the notice. Counts and milliseconds only, never names or IDs.
public struct LibraryRereadLog: Sendable {
    /// When the reread started, nil when none runs.
    private var startedAt: Double?
    /// The reads still out: the playlist list (`playlistsKey`) or a list's ID.
    private var pending: Set<String> = []
    private var reads = 0
    private var failed = 0
    private var changed = false
    private var playlists: (before: Int, after: Int)?
    private var songs = (before: 0, after: 0)
    private var notices = 0
    private static let playlistsKey = "playlist list"
    /// A reread still open this long (a read dropped by a sign-out) is forgotten at the next one.
    static let dropAfter = 120.0

    public init() {}

    /// The line for this action, when it ends a reread.
    public mutating func step(_ action: Action, from before: AppState, effects: [Effect], now: Double) -> String? {
        if action == .libraryStale { start(before, effects: effects, now: now) }
        switch action {
        case .libraryStale:
            return pending.isEmpty ? end(now: now) : nil  // no list was read: nothing to read again
        case .playlistsRefreshed(let lists) where pending.contains(Self.playlistsKey):
            pending.remove(Self.playlistsKey)
            if let lists {
                changed = changed || before.playlistListChanged(lists)
                playlists = (playlists?.before ?? 0, lists.count)
            } else {
                failed += 1
            }
        case .tracksRefreshed(let id, let tracks) where pending.contains(id),
             .artTracksRead(_, let id, let tracks) where pending.contains(id):
            pending.remove(id)
            songIn(id, tracks, before: before)
        default:
            return nil
        }
        return pending.isEmpty ? end(now: now) : nil
    }

    private mutating func start(_ before: AppState, effects: [Effect], now: Double) {
        if let at = startedAt, now - at > Self.dropAfter { self = LibraryRereadLog() }  // a read that never came back
        if startedAt == nil { startedAt = now }
        notices += 1
        for effect in effects {
            switch effect {
            case .refreshPlaylists where !pending.contains(Self.playlistsKey):
                pending.insert(Self.playlistsKey)
                reads += 1
                if playlists == nil {
                    let count = before.library.filter { !Playlist.isHidden($0.id) }.count
                    playlists = (count, count)
                }
            case .refreshTracks(let id) where !pending.contains(id), .readArtTracks(_, let id) where !pending.contains(id):
                pending.insert(id)
                reads += 1
                songs.before += before.allTracks(in: id).count
            default: break
            }
        }
    }

    private mutating func songIn(_ id: String, _ tracks: [Track]?, before: AppState) {
        guard let tracks else { failed += 1; return }
        songs.after += tracks.count
        changed = changed || before.allTracks(in: id).map(\.id) != tracks.map(\.id)
    }

    private mutating func end(now: Double) -> String {
        let ms = startedAt.map { Int(((now - $0) * 1000).rounded()) } ?? 0
        var parts = ["\(reads) reads"]
        if notices > 1 { parts.append("\(notices) notices") }
        if let playlists { parts.append("playlists \(playlists.before) -> \(playlists.after)") }
        if reads > (playlists == nil ? 0 : 1) { parts.append("songs \(songs.before) -> \(songs.after)") }
        if failed > 0 { parts.append("\(failed) failed") }
        parts.append("changed \(changed ? "yes" : "no")")
        parts.append("\(ms) ms")
        self = LibraryRereadLog()
        return "library reread: " + parts.joined(separator: ", ")
    }
}
