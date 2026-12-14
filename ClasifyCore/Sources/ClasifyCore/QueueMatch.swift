/// The keys that can name one song in a player's queue, strongest first (Apple Music, CLA-103):
/// its IDs (library and catalog), its ISRC, and last its title with its artist.
public struct SongKeys: Sendable, Equatable {
    public var ids: [String]
    public var isrc: String?
    public var title: String
    public var artist: String

    public init(ids: [String], isrc: String? = nil, title: String, artist: String) {
        self.ids = ids; self.isrc = isrc; self.title = title; self.artist = artist
    }

    /// Title with artist stays the last key: two songs can share it.
    var ordered: [String] {
        ids.map { "id:" + $0 } + (isrc.map { ["isrc:" + $0] } ?? []) + [Self.name(title, artist)]
    }

    static func name(_ title: String, _ artist: String) -> String { "name:" + title + "\u{1F}" + artist }
}

/// Finds the store ID of the queued song that a player entry plays. A queue entry can carry
/// another ID than the song that was queued (a catalog ID for a library song), so it looks at
/// each key in turn. It never gives an ID that was not queued.
public struct QueueMatch: Sendable {
    private var byKey: [String: String] = [:]

    /// The queued songs with the store IDs that the library gave them. The first song with a
    /// key keeps it.
    public init(_ songs: [(id: String, keys: SongKeys)] = []) {
        for song in songs {
            for key in song.keys.ordered where byKey[key] == nil { byKey[key] = song.id }
        }
    }

    /// The store ID for a resolved entry: the first of its keys, strongest first, that matches.
    public func id(for keys: SongKeys) -> String? {
        keys.ordered.lazy.compactMap { byKey[$0] }.first
    }

    /// The store ID for an entry with no resolved song, by the title and artist that it shows.
    public func id(title: String, artist: String) -> String? {
        byKey[SongKeys.name(title, artist)]
    }

    /// The list's row with the store ID that was picked. CLA-202: a load looks here first, with
    /// no read by ID, because a playlist song that is not in the library can carry an ID that
    /// the reads by ID do not know (iPhone), while its row in the list is the song itself.
    public static func row(of id: String, in list: [(id: String, keys: SongKeys)]) -> Int? {
        list.firstIndex { $0.id == id }
    }

    /// Where a load starts in its list: the row with the store ID that was picked, else the
    /// first row that any of the song's keys names, strongest key first. nil: not in the list.
    /// The song that a load reads by its ID can carry another ID than the list's row
    /// ("Favorite Songs", build 206), so the row's own ID comes first.
    public static func start(of id: String, keys: SongKeys, in list: [(id: String, keys: SongKeys)]) -> (index: Int, byID: Bool)? {
        if let i = row(of: id, in: list) { return (i, true) }
        guard let found = QueueMatch(list).id(for: keys), let i = list.firstIndex(where: { $0.id == found }) else { return nil }
        return (i, false)
    }
}

/// CLA-302: the song that the player's current queue entry plays, kept with the store ID that
/// the poll's match (`QueueMatch`) gave it, so the iPhone's library add takes the song that
/// plays. Each look at the current entry replaces it; an entry with no match clears it, so a
/// hold never gets the song before. `Item` is MusicKit's song in the app; the core has no MusicKit.
public struct PlayingEntry<Item> {
    private var track: String?
    private var item: Item?

    public init() {}

    /// The current entry `entry` plays `item`, which the match gave the store ID `track`. nil
    /// for any of them: no song is kept.
    public mutating func see(entry: String?, item: Item?, track: String?) {
        guard let entry, let item, let track else { self = Self(); return }
        _ = entry  // each entry replaces the last
        self.item = item; self.track = track
    }

    /// The kept song when it is the one with store ID `track`, else nil.
    public func item(for track: String) -> Item? { self.track == track ? item : nil }
}

extension PlayingEntry: Sendable where Item: Sendable {}
