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

    init(cover: String, key: String) { self.cover = cover; self.key = key }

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
    /// Every cover ever held, with the key that showed it: a cover shows on one place or rider
    /// for the whole run, also after it left memory and came back (CTO review of #1018).
    private var owner: [String: Int] = [:]
    /// The tile places, fixed the first time they were asked with albums.
    private var fixed: [Bool]?

    public init() {}

    /// The tile places that show a cover: min(albums, places), spread evenly along the word in
    /// writing order (the first and the last place always on when two or more are).
    public static func onPlaces(albums: Int, places: Int) -> [Bool] {
        var on = Array(repeating: false, count: max(0, places))
        let m = min(max(0, albums), on.count)
        for k in 0..<m {
            on[m == 1 ? 0 : Int((Double(k) * Double(on.count - 1) / Double(m - 1)).rounded())] = true
        }
        return on
    }

    /// The tile places that show a cover on this screen (`onPlaces`), fixed the first time they
    /// are asked with albums: albums that come later (the song covers after the small read, or a
    /// late small read) never add or remove a place the pen may have passed; they go to the riders.
    public mutating func places(albums: Int, places: Int) -> [Bool] {
        if let fixed, fixed.count == places { return fixed }
        let on = Self.onPlaces(albums: albums, places: places)
        if albums > 0 { fixed = on }
        return on
    }

    /// The covers held now, by key.
    public var picks: [Int: String] { held }

    /// The cover for tile place `place`: the one it holds while that one is still loaded, else the
    /// next loaded cover (in `ready` order) that no other tile or rider ever showed. Nil when there
    /// is none.
    public mutating func tile(_ place: Int, ready: [String]) -> String? {
        take(place, from: ready)
    }

    /// The cover for silk rider `rider`: as a tile, but the riders leave the albums the empty tile
    /// places still need: of the `tiles` places on, those with no cover yet keep the first albums
    /// of `covers` that nothing showed, so the tiles still get min(albums, places).
    public mutating func rider(_ rider: Int, ready: [String], covers: [String], tiles: Int) -> String? {
        let key = Self.riderKey + rider
        if let cover = held[key], ready.contains(cover) { return cover }
        let empty = max(0, tiles - held.keys.filter { $0 < Self.riderKey }.count)
        let owner = self.owner
        let kept = Set(covers.filter { owner[$0] == nil }.prefix(empty))
        return take(key, from: ready.filter { !kept.contains($0) })
    }

    private mutating func take(_ key: Int, from ready: [String]) -> String? {
        if let cover = held[key] {
            if ready.contains(cover) { return cover }
            held[key] = nil  // its cover left memory: free it, and take the next free one
        }
        guard let next = ready.first(where: { owner[$0].map { $0 == key } ?? true }) else { return nil }
        held[key] = next
        owner[next] = key
        return next
    }

    /// The play log line at the end of the writing (counts and times only, no names, no IDs):
    /// "first run covers: 185 albums read, 40 loaded at the pen start, 103 at the end, read 640 ms".
    /// `readMs` nil: no covers came.
    public static func logLine(albums: Int, atPen: Int, atEnd: Int, readMs: Int?) -> String {
        "first run covers: \(albums) album\(albums == 1 ? "" : "s") read, \(atPen) loaded at the pen start, "
            + "\(atEnd) at the end, read \(readMs.map { "\($0) ms" } ?? "-")"
    }
}
