import Foundation

// Moved unchanged from `State.swift`. What a library holds: a song, an artist, an album and a playlist.

public struct Track: Equatable, Sendable {
    public var id: String  // Spotify URI
    public var title: String
    public var artist: String
    public var duration: Double  // seconds
    /// The album cover's Spotify image file ID (hex), or nil when the track has none.
    public var coverID: String?
    /// The large cover (about 640 px), for the main menu's large covers. Nil when there is none.
    public var largeCoverID: String?
    /// The album, for the Albums menu. Nil when Spotify does not give it.
    public var album: Album?
    /// The disc and the track's place on it, from 1. Nil when Spotify does not give them.
    public var disc: Int?, number: Int?
    /// Card CR: a local song whose file is not on this Mac now (moved, or on a drive that is
    /// not connected). Its row is gray, a press shows a toast, and play skips it.
    public var missing: Bool
    /// CLA-195: each artist of the song with its ID, in the order of `artist` (Spotify only;
    /// empty elsewhere). The Spotify Artists screen is made from them.
    public var artists: [ArtistRef]
    /// CLA-367 PR 3: the read could not say whether the song has a cover: it has no cover ID,
    /// and the catalog read that finds it was skipped (no network) or failed. Only such a song
    /// keeps a cover ID known before (`AppState.keepingKnownCovers`, the remembered cover IDs);
    /// an answered "no cover" (false) clears it. Not a change of the song: `==` leaves it out,
    /// so a list read again offline does not look changed. Not saved (`ResumeSpot` keeps IDs only).
    public var coverUnknown: Bool

    public init(
        id: String, title: String, artist: String, duration: Double, coverID: String? = nil,
        album: Album? = nil, disc: Int? = nil, number: Int? = nil, largeCoverID: String? = nil,
        missing: Bool = false, artists: [ArtistRef] = [], coverUnknown: Bool = false
    ) {
        self.missing = missing; self.artists = artists
        self.id = id; self.title = title; self.artist = artist; self.duration = duration
        self.coverID = coverID.flatMap { $0.isEmpty ? nil : $0 }
        self.largeCoverID = largeCoverID.flatMap { $0.isEmpty ? nil : $0 }
        self.album = album
        self.disc = disc.flatMap { $0 > 0 ? $0 : nil }
        self.number = number.flatMap { $0 > 0 ? $0 : nil }
        self.coverUnknown = coverUnknown && self.coverID == nil  // a song with a cover ID knows it
    }

    /// Every field but `coverUnknown` (CLA-367 PR 3): whether a read could find the cover is no
    /// change of the song.
    public static func == (a: Track, b: Track) -> Bool {
        a.id == b.id && a.title == b.title && a.artist == b.artist && a.duration == b.duration
            && a.coverID == b.coverID && a.largeCoverID == b.largeCoverID && a.album == b.album
            && a.disc == b.disc && a.number == b.number && a.missing == b.missing && a.artists == b.artists
    }
}

/// CLA-195: one artist of a song: its ID (like `spotify:artist:<id>`) and its name.
public struct ArtistRef: Equatable, Sendable {
    public var id: String, name: String
    public init(id: String, name: String) { self.id = id; self.name = name }

    /// The bridge's `artist_uris` and `artist_names`: each joined with U+001F, in step. An
    /// entry with no ID or no name is left out.
    public static func list(uris: String?, names: String?) -> [ArtistRef] {
        let split = { (text: String?) in (text ?? "").split(separator: "\u{1F}", omittingEmptySubsequences: false) }
        return zip(split(uris), split(names)).compactMap { id, name in
            id.isEmpty || name.isEmpty ? nil : ArtistRef(id: String(id), name: String(name))
        }
    }
}

/// An album, as a liked song names it.
public struct Album: Equatable, Hashable, Sendable {
    public var id: String  // Spotify URI, like "spotify:album:<id>"
    public var name: String
    /// The album's artists, joined with ", ". Nil when Spotify gives none.
    public var artist: String?

    public init(id: String, name: String, artist: String? = nil) {
        self.id = id; self.name = name
        self.artist = artist.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// True for an album URI. A song list of an album (`Screen.tracks` with this ID) shows the
    /// album's songs from Liked Songs.
    public static func isID(_ id: String) -> Bool {
        id.hasPrefix("spotify:album:") || id.hasPrefix("applemusic:album:") || id.hasPrefix(LocalID.albumPrefix)
    }

    /// The songs of album `id` among `tracks`, in disc and track order. Songs with no number
    /// keep their order, after the numbered ones of their disc.
    public static func songs(_ id: String, in tracks: [Track]) -> [Track] {
        let songs = tracks.enumerated().filter { $0.element.album?.id == id }
        let order = { (e: (offset: Int, element: Track)) in (e.element.disc ?? 1, e.element.number ?? Int.max, e.offset) }
        return songs.sorted { order($0) < order($1) }.map(\.element)
    }

    /// The album from the bridge's fields, where "" means missing. Nil with no album URI.
    public static func from(id: String?, name: String?, artist: String?) -> Album? {
        guard let id, !id.isEmpty else { return nil }
        return Album(id: id, name: name ?? "", artist: artist)
    }
}

extension Album {
    /// CLA-250: a song joins a library album when the album's name and the song's artist give
    /// the same key as the library album's name with its artist or one of its songs' artists
    /// (case and accents aside).
    static func joinKey(_ name: String, _ artist: String) -> String {
        SortKey(name).name + "\u{1F}" + SortKey(artist).name
    }

    /// Sorts names that start with a letter after the others, then by the name with no case or accents.
    struct SortKey: Comparable {
        var letter: Bool, name: String

        init(_ name: String) {
            #if DEBUG
            Self.folds?.add()  // reads off main, PR 1 (tests only): counts the folds of a sort
            #endif
            self.name = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            letter = self.name.first?.isLetter ?? false
        }

        #if DEBUG
        /// Reads off main, PR 1 (tests only, not in a release build): counts the keys made, each
        /// one fold of a name. Nil outside the test that sets it.
        @TaskLocal static var folds: FoldCount?
        #endif

        static func < (a: SortKey, b: SortKey) -> Bool { (a.letter ? 1 : 0, a.name) < (b.letter ? 1 : 0, b.name) }
    }

    /// The letter that an album name sorts under, as Cover Flow's letter jump shows it: the
    /// first letter in capitals, with no accent, or "#" for a number or a symbol.
    public static func letter(_ name: String) -> String {
        let key = SortKey(name)
        guard key.letter, let first = key.name.first else { return "#" }
        return String(first).uppercased()
    }
}

public struct Playlist: Equatable, Sendable {
    /// Spotify URI. Liked Songs uses `Playlist.likedSongsID`.
    public var id: String
    public var name: String
    /// Empty until the tracks are read. `AppState.loadedTracks` says which playlists are read.
    public var tracks: [Track]
    /// From the playlist list, so it is known before the tracks are read.
    public var trackCount: Int
    /// CLA-220: the playlist's own cover from the playlist list (Apple Music), about 300 px,
    /// and a large one, about 640 px, as `Track.coverID` and `Track.largeCoverID`. Nil when
    /// the service gives none that `CoverURL` allows.
    public var coverID: String?
    public var largeCoverID: String?
    /// CLA-254: `coverID` is not the playlist's own picture but its first song's, which the
    /// library found when the list was read. Songs read later win over it.
    public var coverFromSong = false

    public static let likedSongsID = "liked"

    /// CLA-254: the cover of the first song that has one, small and large, for a playlist with
    /// no own picture. Nil for no songs or no song with a cover. `serverFirst` (#1453, the
    /// iPhone): a picture stored with a song only when no song has a server cover.
    public static func songCover(_ tracks: [Track], serverFirst: Bool = false) -> (small: String, large: String?)? {
        songCover(tracks, known: nil, serverFirst: serverFirst, remembered: { _ in nil })
    }
    /// A reread's song cover: as `songCover`, but songs that came with no cover at all (offline,
    /// the catalog read was skipped or failed) keep the `known` cover. An empty playlist has none.
    public static func songCover(_ tracks: [Track], known: (small: String, large: String?)?,
                                 serverFirst: Bool = false) -> (small: String, large: String?)? {
        songCover(tracks, known: known, serverFirst: serverFirst, remembered: { _ in nil })
    }
    /// Build 131: as `songCover(_:known:)`, and a song whose cover the read could not say
    /// (`coverUnknown`, a start with no network) gives its `remembered` cover. The first song with
    /// a cover, found or remembered, wins.
    public static func songCover(_ tracks: [Track], known: (small: String, large: String?)?, serverFirst: Bool = false,
                                 remembered: (String) -> (small: String, large: String?)?) -> (small: String, large: String?)? {
        guard !tracks.isEmpty else { return nil }
        var own: (small: String, large: String?)?
        for t in tracks {
            guard let cover = t.coverID.map({ ($0, t.largeCoverID) }) ?? (t.coverUnknown ? remembered(t.id) : nil) else { continue }
            guard serverFirst, LibraryCover.isOne(cover.0) else { return cover }
            own = own ?? cover
        }
        return own ?? known
    }
    /// The songs of the library's albums, each carrying its album (Apple Music only, where
    /// Albums and Cover Flow show the library's own albums, as the Music app's Library does). It is never a Playlists row, a play context or a playlist count.
    public static let libraryID = "library:all"

    /// All songs of the library, for the Songs row (Apple Music only, card BN), in title order
    /// (`Track.titleOrder`). It is never a Playlists row or a playlist count.
    public static let songsID = "library:songs"
    /// CLA-223: the Songs setting All (Apple Music): the library's songs and every playlist's
    /// songs, each song once, in title order. The Songs row opens it and Shuffle Songs plays it.
    /// It is never a Playlists row, a search result, a Cover Flow cover or a playlist count; the
    /// `Library` builds it and the player plays it as one list.
    public static let allSongsID = "library:everything"
    /// An artist's songs, for a row of the Artists screen (card BN): its ID from the `Library`.
    public static func isArtistID(_ id: String) -> Bool {
        id.hasPrefix("applemusic:artist:") || id.hasPrefix("spotify:artist:") || id.hasPrefix(LocalID.artistPrefix)
    }

    /// The list is not a playlist: Liked Songs, the whole library, all songs, an artist or an album.
    public static func isHidden(_ id: String) -> Bool {
        id == likedSongsID || id == libraryID || id == songsID || id == allSongsID || isArtistID(id) || Album.isID(id)
    }

    /// Names in list order (card BN): numbers and symbols first, then A to Z, with no regard to
    /// case or accents, and a leading "The " left out, so "The Lowlights" sorts under L.
    public static func nameOrder(_ a: String, _ b: String) -> Bool { Album.SortKey(dropThe(a)) < Album.SortKey(dropThe(b)) }

    /// `items` in `nameOrder` of `name`, equal names in their order. Reads off main, PR 1: one
    /// key (one fold) per item, made before the sort, where the sort with `nameOrder` folds two
    /// names at each compare (Jason's 141 log: "order 25 ms" for 775 songs).
    public static func byName<T>(_ items: [T], _ name: (T) -> String) -> [T] {
        byName(items, name) { _, _ in false }
    }

    /// As `byName`, and `then` orders the items with equal names before their order in `items`.
    static func byName<T>(_ items: [T], _ name: (T) -> String, then: (T, T) -> Bool) -> [T] {
        let keyed = items.enumerated().map { (key: Album.SortKey(dropThe(name($0.element))), offset: $0.offset, item: $0.element) }
        return keyed.sorted { a, b in
            if a.key != b.key { return a.key < b.key }
            if then(a.item, b.item) { return true }
            if then(b.item, a.item) { return false }
            return a.offset < b.offset
        }.map(\.item)
    }
    static func dropThe(_ name: String) -> String {
        name.lowercased().hasPrefix("the ") && name.count > 4 ? String(name.dropFirst(4)) : name
    }

    public init(
        id: String, name: String, tracks: [Track], trackCount: Int? = nil, coverID: String? = nil, largeCoverID: String? = nil,
        coverFromSong: Bool = false
    ) {
        self.id = id; self.name = name; self.tracks = tracks; self.trackCount = trackCount ?? tracks.count
        self.coverID = coverID; self.largeCoverID = largeCoverID; self.coverFromSong = coverFromSong
    }
}
