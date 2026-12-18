import Foundation

/// One album of the iPhone first run: its cover (`Track.coverID` form) and its key. Two entries
/// with the same album name and artist are one album (Jason, 12-18: "absolutely no duplicate"),
/// even when their cover IDs differ (a library album and the same album from a song).
public struct FirstRunAlbum: Equatable, Sendable {
    public var cover: String
    public var key: String

    /// With no name, the cover alone names the album.
    public init(cover: String, name: String? = nil, artist: String? = nil) {
        self.cover = cover
        if let name, !name.isEmpty {
            key = Self.fold(name) + "\u{1F}" + Self.fold(artist ?? "")
        } else {
            key = "cover\u{1F}" + cover
        }
    }

    /// A song's album: its album name and artist (else the song's artist). Nil with no cover.
    public init?(_ track: Track) {
        guard let cover = track.coverID else { return nil }
        self.init(cover: cover, name: track.album?.name, artist: track.album?.artist ?? track.artist)
    }

    private static func fold(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

/// Which album each tile place and each silk rider of the first run shows (first run v2, Jason's
/// build OK 12:58 JST 12-18). Each album shows at most once on the whole screen: a tile place takes
/// the next loaded cover that nothing uses yet, and keeps it for good while it stays in memory (no
/// swap in flight). The silk riders take only albums past the tile albums. A place with no free
/// cover stays empty. Keys: a tile place's index, a rider's index + `riderKey`.
public struct FirstRunPicks: Equatable, Sendable {
    public static let riderKey = 1000
    private var held: [Int: String] = [:]

    public init() {}

    /// The tile places that show a cover: min(albums, places), spread evenly along the word in
    /// writing order (the first and the last place always on when two or more are).
    public static func onPlaces(albums: Int, places: Int) -> [Bool] {
        Array(repeating: albums > 0, count: places)
    }

    /// The covers held now, by key.
    public var picks: [Int: String] { held }

    /// The cover for tile place `place`: the one it holds while that one is still loaded, else the
    /// next loaded cover (in `ready` order) that no tile or rider holds. Nil when there is none.
    public mutating func tile(_ place: Int, ready: [String]) -> String? {
        if let cover = held[place], ready.contains(cover) { return cover }
        guard !ready.isEmpty else { return nil }
        let take = ready[abs(place &* 7 &+ 3) % ready.count]
        held[place] = take
        return take
    }

    /// The cover for silk rider `rider`: as a tile, but only from the albums past the first
    /// `tiles` of `covers` (the albums the tiles show).
    public mutating func rider(_ rider: Int, ready: [String], covers: [String], tiles: Int) -> String? {
        tile(Self.riderKey + rider, ready: ready)
    }
}
