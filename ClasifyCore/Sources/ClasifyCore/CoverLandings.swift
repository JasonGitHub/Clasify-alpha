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
    /// The whole list again with every cover, at the end of a list with playlist songs: the album of
    /// such a song takes its ID from its cover (`OutsideAlbumKeys`). It goes in as a reread's answer
    /// (`takeReread`), so each screen keeps its selection.
    public var tracks: [Track]?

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
    /// The covers that landed, and the songs with none, by list: a part can come just before the
    /// list's names are in the store.
    var answers: [String: Answers] = [:]
    struct Answers: Equatable, Sendable {
        var landed: [String: CatalogCover] = [:], none: Set<String> = []
        /// The whole list (`CoverLanding.tracks`), when it came before the names.
        var full: [Track]?
    }
    /// The lists that give the albums and artists from outside the library (All, Favorite Songs),
    /// from their read's start until their whole list is in (`AppState.outsideWaits`).
    var held: Set<String> = []

    func landed(_ song: String) -> CatalogCover? {
        for list in answers.values { if let cover = list.landed[song] { return cover } }
        return nil
    }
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
            // The names of a list that ended took its answers in; one with no names yet keeps them.
            reads.answers = reads.answers.filter { $0.key != landing.list && (reads.running.contains($0.key) || !loadedTracks.contains($0.key)) }
            reads.startedAt[landing.list] = now
            reads.running.insert(landing.list)
            if landing.list == Playlist.allSongsID || landing.list == Playlist.likedSongsID { reads.held.insert(landing.list) }
        case .found, .ended:
            guard reads.running.contains(landing.list) else { return false }
            reads.answers[landing.list, default: .init()].landed.merge(landing.covers) { _, new in new }
            reads.answers[landing.list, default: .init()].none.formUnion(landing.none)
            fillUnknownCovers(none: landing.none, overOwn: features.ownCovers) { id in landing.covers[id].map { ($0.small, $0.large) } }
            if landing.step == .ended {
                reads.running.remove(landing.list); reads.ended += 1
                // #1453: an own cover that waited for the album's server cover (`withoutExtraOwnCovers`).
                if features.ownCovers, landing.list == albumsList,
                   library.first(where: { $0.id == landing.list })?.tracks.contains(where: { $0.coverID.map(LibraryCover.isOne) == true }) == true {
                    albumLists = AlbumListCache()
                }
                if !loadedTracks.contains(landing.list) {  // before the names: they take it in
                    reads.held.remove(landing.list)
                    if let tracks = landing.tracks { reads.answers[landing.list, default: .init()].full = tracks }
                }
            }
        }
        coverReadsBox.value = reads
        return !landing.covers.isEmpty
    }

    /// #1425: the albums and artists from outside the library stay out while the covers of All are on
    /// their way: their album IDs come from the covers. Then they join once.
    var outsideWaits: Bool { coverReads.held.contains(Playlist.allSongsID) }

    /// The list that goes in at the end of `landing`'s read, over its names: the whole list, or for
    /// one that held its albums out (`CoverReads.held`), the songs it has, so they join also after a
    /// failed read. Nil when there is none, or the names are not in yet.
    func wholeList(_ landing: CoverLanding) -> [Track]? {
        guard landing.step == .ended, coverReads.running.contains(landing.list), loadedTracks.contains(landing.list) else { return nil }
        return landing.tracks ?? (coverReads.held.contains(landing.list) ? allTracks(in: landing.list) : nil)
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
