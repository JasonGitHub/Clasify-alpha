import Foundation

/// One album of the iPhone first run: its cover (`Track.coverID` form) and its key. Two entries
/// with the same album name and artist are one album (Jason, 12-18: "absolutely no duplicate"),
/// even when their cover IDs differ (a library album and the same album from a song).
/// The first run's small read (`Library.firstRunCovers`): its albums with covers, and how many
/// albums the library has, counted up to the read's limit (0: not counted).
public struct FirstRunSmallRead: Equatable, Sendable {
    public var albums: [FirstRunAlbum]
    public var libraryAlbums: Int

    public init(albums: [FirstRunAlbum] = [], libraryAlbums: Int = 0) {
        self.albums = albums
        self.libraryAlbums = libraryAlbums
    }
}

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

    /// Codex P2 on #1038: the songs of the small read with the artist the first read keys their
    /// album by. The first read gives a library song its library album (title + album artist,
    /// `AppleMusicReads.tracks(of:)`), so a compilation is one album. A song takes the album artist
    /// of the album with its title in `albums` (the small album read): the only one, else the one
    /// whose artist is the song's. Else (not read, or no match) it keeps the song's artist.
    public static func withLibraryArtists(_ songs: [(album: String?, artist: String)],
                                          albums: [(name: String, artist: String)]) -> [(album: String?, artist: String)] {
        var byTitle: [String: [String]] = [:]
        for album in albums { byTitle[fold(album.name), default: []].append(album.artist) }
        return songs.map { song in
            guard let name = song.album, let artists = byTitle[fold(name)] else { return song }
            if artists.count == 1 { return (name, artists[0]) }
            return (name, artists.first { fold($0) == fold(song.artist) } ?? song.artist)
        }
    }

    /// CTO on #1038: the library albums the tile places are for, from the small count read (up to
    /// `limit` albums, whether each has an artwork). Only albums that can get a cover count, so no
    /// place waits for an album with no art. A read that reached its limit may have more albums
    /// past it, so it counts as the limit, as on main, where the first read sees them all.
    public static func placeCount(hasArt: [Bool], limit: Int) -> Int {
        hasArt.count >= limit ? limit : hasArt.filter { $0 }.count
    }

    /// Plan C (CTO OK 19:18 JST 12-18): the small read's songs to ask the catalog for: the first
    /// song of each album, at most `limit`, in order. An album is its name and the artist given
    /// (`withLibraryArtists`: the album artist), the key the first read gives the same song
    /// (`init(_ track:)`). Songs with no album name
    /// are left to the first read.
    public static func onePerAlbum(_ songs: [(album: String?, artist: String)], limit: Int) -> [Int] {
        var keys = Set<String>(), out: [Int] = []
        for (i, song) in songs.enumerated() where out.count < limit {
            guard let name = song.album, !fold(name).isEmpty else { continue }
            let key = FirstRunAlbum(cover: "", name: name, artist: song.artist).key
            if keys.insert(key).inserted { out.append(i) }
        }
        return out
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

    /// When each tile place was first drawn, and whether that was on time: at its entry on the
    /// silk (it rode in) or later, when its cover loaded late (it popped in). For the log line.
    private var firstDrawn: [Int: Bool] = [:]

    /// Tile place `place` is drawn at `t`; it enters the silk at `entry`. Counted once.
    public mutating func drawn(_ place: Int, at t: Double, entry: Double) {
        guard firstDrawn[place] == nil else { return }
        firstDrawn[place] = t <= entry + Self.onTime
    }
    /// A tile first drawn within this time after its entry rode in (two frames at 60 Hz).
    public static let onTime = 2.0 / 60

    /// The tile places drawn so far that rode in, and those that popped in late.
    public var rodeIn: Int { firstDrawn.values.filter { $0 }.count }
    public var poppedLate: Int { firstDrawn.values.filter { !$0 }.count }

    /// The second play log line at the end of the writing (counts and times only): the tile
    /// places on, how they came, and when the reads answered after Allow, in ms ("-": not yet).
    /// "first run tiles: 77 places, 29 on, 3 rode in, 26 popped late; reads: first 1290 ms, all 2410 ms"
    public static func tilesLine(places: Int, on: Int, rodeIn: Int, popped: Int, firstMs: Int?, allMs: Int?, allFailed: Bool) -> String {
        let all = allFailed ? "failed" : allMs.map { "\($0) ms" } ?? "-"
        return "first run tiles: \(places) places, \(on) on, \(rodeIn) rode in, \(popped) popped late; "
            + "reads: first \(firstMs.map { "\($0) ms" } ?? "-"), all \(all)"
    }

    /// The play log line at the end of the writing (counts and times only, no names, no IDs):
    /// "first run covers: 185 albums read, known at 640 ms, loaded at the pen start 40 of 103, 103 at the end".
    /// `knownMs`: the first covers after Allow, nil when none came. `atPenOf`: the covers known at the pen start.
    public static func logLine(albums: Int, knownMs: Int?, atPen: Int, atPenOf: Int, atEnd: Int) -> String {
        "first run covers: \(albums) album\(albums == 1 ? "" : "s") read, known at \(knownMs.map { "\($0) ms" } ?? "-"), "
            + "loaded at the pen start \(atPen) of \(atPenOf), \(atEnd) at the end"
    }
}
