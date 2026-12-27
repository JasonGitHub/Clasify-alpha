/// #1425 (`Features.listFirst`): a first list read gives its names before Apple gave all its
/// covers (`CatalogCoverReader.coversEarly`). Each part of the covers lands by song ID with
/// `.coversFound`: only the cover of a song whose cover is not known yet (`Track.coverUnknown`)
/// changes. No row, ID, order or queue does. Memory only.
public struct CoverLanding: Equatable, Sendable {
    /// `started`: the read of the list began. `found`: some covers. `ended`: the last covers, or
    /// none when all came with the names or the read failed.
    public enum Step: Equatable, Sendable { case started, found, ended }

    public var list: String, step: Step
    /// The covers by song ID (`Track.id`), and the songs that Apple answered with no cover.
    public var covers: [String: CatalogCover], none: Set<String>

    public init(list: String, step: Step, covers: [String: CatalogCover] = [:], none: Set<String> = []) {
        self.list = list; self.step = step; self.covers = covers; self.none = none
    }
}

/// The first reads whose covers come after the names, in the store.
struct CoverReads: Equatable, Sendable {
    /// When the read of each list began, and the lists whose covers still come.
    var startedAt: [String: Double] = [:], running: Set<String> = []
    /// How many of them ended: the cover ID file is looked at again then (`CoverIDWrites`).
    var ended = 0
    /// The covers that landed, and the songs with none: a part can come just before the names are
    /// in the store.
    var landed: [String: CatalogCover] = [:], none: Set<String> = []
}

extension AppState {
    var coverReads: CoverReads { coverReadsBox.value }

    /// `.coversFound`. A sign-out forgets the reads (`signOut`), so a late part finds no list. True
    /// when covers came.
    mutating func land(_ landing: CoverLanding, at now: Double) -> Bool {
        guard features.listFirst else { return false }
        var reads = coverReads
        switch landing.step {
        case .started:
            if reads.running.isEmpty { (reads.landed, reads.none) = ([:], []) }
            reads.startedAt[landing.list] = now
            reads.running.insert(landing.list)
        case .found, .ended:
            guard reads.running.contains(landing.list) else { return false }
            reads.landed.merge(landing.covers) { _, new in new }
            reads.none.formUnion(landing.none)
            fillUnknownCovers(none: landing.none) { id in landing.covers[id].map { ($0.small, $0.large) } }
            if landing.step == .ended { reads.running.remove(landing.list); reads.ended += 1 }
        }
        coverReadsBox.value = reads
        return !landing.covers.isEmpty
    }

    /// Log only: when a list of these reads first shows its names, and when its last cover came, in
    /// ms from the start of its read. Counts and times, no IDs or names.
    func coverReadLine(_ action: Action, before: AppState, now: Double) -> String? {
        func line(_ what: String, _ list: String) -> String? {
            guard let start = coverReads.startedAt[list] else { return nil }
            let songs = library.first { $0.id == list }?.tracks ?? []
            let covers = songs.count { $0.coverID != nil }, unknown = songs.count { $0.coverUnknown }
            return "\(what) \(Playlist.logName(list)): \(songs.count) songs, \(covers) covers, \(unknown) not known, "
                + "\(Int(((now - start) * 1000).rounded())) ms"
        }
        switch action {
        case .tracksLoaded(_, let list, _), .artTracksRead(_, let list, _):
            return loadedTracks.contains(list) && !before.loadedTracks.contains(list) ? line("names shown", list) : nil
        case .coversFound(let landing):
            // All covers in time: the read ends before its names show, and their line says it.
            return before.coverReads.ended != coverReads.ended && loadedTracks.contains(landing.list) ? line("all covers known", landing.list) : nil
        default: return nil
        }
    }
}
