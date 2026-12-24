/// CLA-381 (log only): what one library change reread costs and whether it found a change.
/// `.libraryStale` (the iPhone's library change notice, CLA-274) starts quiet reads of the lists
/// that are read: the playlist list, the list on screen, Cover Flow's All list. An answer that
/// asks for its list again (`readAgainIfOld`: a second notice came while it ran) keeps the
/// reread open until that read is in too (Codex on #1311). When the last read is in, one play
/// log line: the reads, the counts before -> after, changed yes / no (the last answers against
/// the lists at the first notice), and the time since the first notice. Counts and
/// milliseconds only, never names or IDs.
public struct LibraryRereadLog: Sendable {
    /// When the reread started, nil when none runs.
    private var startedAt: Double?
    /// The reads still out: the playlist list (`playlistsKey`) or a list's ID.
    private var pending: Set<String> = []
    private var reads = 0
    private var failed = 0
    private var notices = 0
    /// Each read list at the first notice, and its last answer: song IDs, or for the playlist
    /// list its playlists' IDs and names.
    private var before: [String: [String]] = [:]
    private var after: [String: [String]] = [:]
    /// The playlist list's key, as the reducer's (`refreshing`, `staleReads`).
    private static let playlistsKey = AppState.readKey(.playlists)
    /// A reread still open this long (a read dropped by a sign-out) is forgotten at the next one.
    static let dropAfter = 120.0

    public init() {}

    /// The line for this action, when it ends a reread.
    public mutating func step(_ action: Action, from state: AppState, effects: [Effect], now: Double) -> String? {
        let key: String
        let answer: [String]?
        switch action {
        case .libraryStale:
            if let at = startedAt, now - at > Self.dropAfter { self = LibraryRereadLog() }  // a read that never came back
            if startedAt == nil { startedAt = now }
            notices += 1
            running(state)
            follow(effects, state: state)
            return pending.isEmpty ? end(now: now) : nil  // no list was read: nothing to read again
        case .playlistsRefreshed(let lists) where pending.contains(Self.playlistsKey):
            (key, answer) = (Self.playlistsKey, lists.map(Self.playlistWords))
        case .tracksRefreshed(let id, let tracks) where pending.contains(id),
             .artTracksRead(_, let id, let tracks) where pending.contains(id):
            (key, answer) = (id, tracks.map { $0.map(\.id) })
        default:
            return nil
        }
        pending.remove(key)
        if let answer { after[key] = answer } else { failed += 1 }
        // A read that ran during a later notice (`staleReads`) reads its list again.
        if state.staleReads.contains(key) { follow(effects, state: state, only: key) }
        return pending.isEmpty ? end(now: now) : nil
    }

    /// The reads that these effects start: all of them at a notice, afterwards only the list
    /// `only` read again.
    private mutating func follow(_ effects: [Effect], state: AppState, only: String? = nil) {
        for effect in effects {
            let key: String
            switch effect {
            case .refreshPlaylists: key = Self.playlistsKey
            case .refreshTracks(let id), .readArtTracks(_, let id): key = id
            default: continue
            }
            guard only.map({ $0 == key }) ?? true, !pending.contains(key) else { continue }
            pending.insert(key)
            reads += 1
            if before[key] == nil { before[key] = Self.words(key, state) }
        }
    }

    /// Codex on #1311 (round 2): the quiet reads that already run at a notice (an `.activated`
    /// reread, a cover read). The notice starts no second read of their lists: their answers
    /// read them again (`staleReads`), so the reread waits for those too. Not the artists list,
    /// whose answer this log does not follow.
    private mutating func running(_ state: AppState) {
        for key in state.refreshing.union(state.artReads.keys) where key != AppState.artistsKey && !pending.contains(key) {
            pending.insert(key)
            reads += 1
            if before[key] == nil { before[key] = Self.words(key, state) }
        }
    }

    private static func words(_ key: String, _ state: AppState) -> [String] {
        key == playlistsKey ? playlistWords(state.library.filter { !Playlist.isHidden($0.id) }) : state.allTracks(in: key).map(\.id)
    }

    /// A playlist list as words to compare: IDs and names, as `playlistListChanged`.
    private static func playlistWords(_ lists: [Playlist]) -> [String] { lists.map(\.id) + lists.map(\.name) }

    private mutating func end(now: Double) -> String {
        let ms = startedAt.map { Int(((now - $0) * 1000).rounded()) } ?? 0
        let changed = before.contains { key, words in after[key].map { $0 != words } ?? false }
        var parts = ["\(reads) reads"]
        if notices > 1 { parts.append("\(notices) notices") }
        let count = { (key: String, words: [String]?) in (words?.count ?? 0) / (key == Self.playlistsKey ? 2 : 1) }
        if let words = before[Self.playlistsKey] {
            parts.append("playlists \(count(Self.playlistsKey, words)) -> \(count(Self.playlistsKey, after[Self.playlistsKey] ?? words))")
        }
        let lists = before.keys.filter { $0 != Self.playlistsKey }
        if !lists.isEmpty {
            let old = lists.reduce(0) { $0 + count($1, before[$1]) }
            let new = lists.reduce(0) { $0 + count($1, after[$1] ?? before[$1]) }
            parts.append("songs \(old) -> \(new)")
        }
        if failed > 0 { parts.append("\(failed) failed") }
        parts.append("changed \(changed ? "yes" : "no")")
        parts.append("\(ms) ms")
        self = LibraryRereadLog()
        return "library reread: " + parts.joined(separator: ", ")
    }
}
