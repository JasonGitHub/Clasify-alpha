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
    /// The covers that landed: a part can come just before the names are in the store.
    var landed: [String: CatalogCover] = [:]
}

extension AppState {
    var coverReads: CoverReads { coverReadsBox.value }

    mutating func land(_ landing: CoverLanding, at now: Double) {}
}
