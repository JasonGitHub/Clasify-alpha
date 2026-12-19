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

/// Covers flow (Jason's build OK 12:26 JST 12-19, spec covers-flow-build-spec.md 2): which album
/// each flowing cover (a slot) shows. The covers loop through the albums in list order (Jason
/// 14:05 JST 12-19: "they may never repeat consecutively, but entire thing can loop"): slot i
/// shows album i mod the album count (`album(for:count:)`), so on each silk wave a cover is never
/// next to the same album (2 or more albums). One album shows once at a time. A slot fixes its
/// album as its fade-in starts; when that picture is not in memory then, it takes the next one in
/// list order that is (never the cover before it on its wave); with none it stays empty for its
/// whole crossing (CTO: no pop-in, no swap in flight).
public struct FirstRunPicks: Equatable, Sendable {
    private var held: [Int: String] = [:]
    private var decided: Set<Int> = []
    /// The covers drawn on each wave, in slot order (slots on a wave are picked in that order).
    private var drawnOnLane: [Int: [String]] = [:]
    private var shown: Set<String> = []
    /// For the log line: the slots that came empty, and the covers that came again.
    public private(set) var empty = 0, repeats = 0

    public init() {}

    /// One flowing cover (mock chip 10 `FLW`), in the mock's canvas units (600 = the screen's
    /// width, 2 a point): born at `born` (s from Allow), on silk wave `lane` at `f` across it,
    /// depth `z` (speed, size, alpha). Glossy cards (mock chip 11, Jason's build OK 14:16 JST
    /// 12-19): it moves right to left at 70 + 30 z units a second, so near cards pass far ones.
    public struct Slot: Equatable, Sendable {
        public let born: Double, lane: Int, f: Double, z: Double
        /// Units a second, right to left: 70 + 30 z when cards pass each other (15 albums or
        /// more), else 85 for all (chip 10: no passing, so no album comes next to itself;
        /// Designer 2, 12-19).
        public func speed(passing: Bool = true) -> Double { passing ? 70 + 30 * z : 85 }
        /// Its middle's x at `t`.
        public func x(at t: Double, passing: Bool = true) -> Double { 650 - speed(passing: passing) * (t - born) }
        /// It fades in over 0.5 s from here: no cover shows before `w0`.
        public var fadeInAt: Double { max(born, FirstRunPicks.w0) }
        /// It is on the screen at `t` (gone at x < -60).
        public func shows(at t: Double, passing: Bool = true) -> Bool { t >= fadeInAt && x(at: t, passing: passing) >= -60 }
        /// Its size in canvas units before it grows (13 to 20 points; chip 11 `26 + 14 z`).
        public var size: Double { 26 + 14 * z }
        /// Its place across its wave (chip 11 `ff`): a little wider than `f`.
        public var across: Double { 0.5 + (f - 0.5) * 1.2 }
    }

    /// The covers start to show at 0.5 s (mock `W0`).
    public static let w0 = 0.5

    /// The 90 slots (mock `FLW`, seed 31): lanes take turns; on each lane the first is born at
    /// `w0` - 1.6 s plus a gap, then every 0.34 + 0.5 x rnd s, so the gaps are uneven and the
    /// slots born before `w0` are already across the screen when they fade in.
    public static let slots: [Slot] = {
        var s: Int64 = 31
        func rnd() -> Double {
            s = s * 16807 % 2_147_483_647
            return Double(s) / 2_147_483_647
        }
        var born = [FirstRunPicks.w0 - 1.6, FirstRunPicks.w0 - 1.6]
        return (0..<90).map { i in
            let z = rnd(), lane = i % 2
            born[lane] += 0.34 + 0.5 * rnd()
            return Slot(born: born[lane], lane: lane, f: 0.22 + 0.56 * rnd(), z: z)
        }
    }()

    /// The slots in the order they are born.
    static let order: [Int] = slots.indices.sorted { slots[$0].born < slots[$1].born }

    /// From this many albums the cards move at their own speeds and pass each other.
    public static let passingFrom = 15
    /// Each slot's speed rule, fixed as it starts to show, so a later read that changes the album
    /// count never makes a card on the screen jump.
    private var passingOf: [Int: Bool] = [:]

    /// Whether slot `slot` moves at its own speed: fixed once it showed, else by `albums`.
    public func passing(_ slot: Int, albums: Int) -> Bool { passingOf[slot] ?? (albums >= Self.passingFrom) }
    /// Slot `slot`'s x at `t` (`albums`: the album count now).
    public func x(_ slot: Int, at t: Double, albums: Int) -> Double { Self.slots[slot].x(at: t, passing: passing(slot, albums: albums)) }

    /// The slots on the screen at `t` that show a cover, with it. A slot that starts to show
    /// picks its cover now (`pick`), in the order the slots are born, so a frame at any time
    /// gives the same picks.
    public mutating func frame(at t: Double, covers: [String], ready: Set<String>) -> [(slot: Int, cover: String)] {
        // Passing needs 15 albums WITH a picture (Codex on #1058): with fewer in memory the
        // stand-ins repeat, and passing would bring a repeat next to itself.
        let inMemory = covers.reduce(0) { $0 + (ready.contains($1) ? 1 : 0) }
        let visible = Self.order.filter { Self.slots[$0].shows(at: t, passing: passing($0, albums: inMemory)) }
        var onScreen: [Int: String] = [:]
        for i in visible where decided.contains(i) { onScreen[i] = held[i] }
        for i in visible where !decided.contains(i) {
            passingOf[i] = passing(i, albums: inMemory)
            onScreen[i] = pick(i, covers: covers, ready: ready, onScreen: Set(onScreen.values))
        }
        return visible.compactMap { i in onScreen[i].map { (slot: i, cover: $0) } }
    }

    /// The covers the slots hold, by slot.
    public var picks: [Int: String] { held }
    /// The slots that showed a cover.
    public var drawn: Int { held.count }

    /// The album slot `slot` shows, of `count` (nil with none): slot i takes album i mod count.
    /// The lanes take turns (slot i is on lane i mod 2), so the next cover on the same wave is
    /// slot i + 2, which shows another album when count > 2. With 2 albums each wave takes them
    /// in turn: slot i takes album (i / 2 + i) mod 2.
    public static func album(for slot: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        return count == 2 ? (slot / 2 + slot) % 2 : slot % count
    }

    /// How many covers drawn before it on its wave a passing card must differ from: a card can
    /// come next to one up to 6 places back on its wave (slots 2 to 12 apart; their speeds are
    /// fixed). A card that never passes differs from the one before it.
    public static let passingNeighbours = 6

    /// Slot `slot` starts to fade in. `covers`: the albums' covers in list order; `ready`: the
    /// ones in memory; `onScreen`: the covers that the other slots on the screen show (one album
    /// shows once at a time). It takes its album (`album(for:count:)`); when that picture is not
    /// in memory, or a card it can come next to on its wave shows it, the next album in list
    /// order that fits (Codex on #1057 and #1058: no album next to itself, also while pictures
    /// load). Asked again, a slot keeps its answer (also nil).
    public mutating func pick(_ slot: Int, covers: [String], ready: Set<String>, onScreen: Set<String>) -> String? {
        guard decided.insert(slot).inserted else { return held[slot] }
        let lane = slot % 2
        let near = Set((drawnOnLane[lane] ?? []).suffix((passingOf[slot] ?? false) ? Self.passingNeighbours : 1))
        if let start = Self.album(for: slot, count: covers.count) {
            for step in 0..<covers.count {
                let cover = covers[(start + step) % covers.count]
                guard ready.contains(cover) else { continue }
                if covers.count == 1 ? onScreen.contains(cover) : near.contains(cover) { continue }
                held[slot] = cover
                drawnOnLane[lane, default: []].append(cover)
                if !shown.insert(cover).inserted { repeats += 1 }
                return cover
            }
        }
        empty += 1
        return nil
    }

    /// The flow's play log line, once at the fade (counts only):
    /// "first run flow: 185 albums, 24 covers shown, 0 empty, 0 again".
    public static func flowLine(albums: Int, shown: Int, empty: Int, again: Int) -> String {
        "first run flow: \(albums) album\(albums == 1 ? "" : "s"), \(shown) covers shown, \(empty) empty, \(again) again"
    }

    /// The play log line at the end of the writing (counts and times only, no names, no IDs):
    /// "first run covers: 185 albums read, known at 640 ms, loaded at the pen start 40 of 103, 103 at the end".
    /// `knownMs`: the first covers after Allow, nil when none came. `atPenOf`: the covers known at the pen start.
    public static func logLine(albums: Int, knownMs: Int?, atPen: Int, atPenOf: Int, atEnd: Int) -> String {
        "first run covers: \(albums) album\(albums == 1 ? "" : "s") read, known at \(knownMs.map { "\($0) ms" } ?? "-"), "
            + "loaded at the pen start \(atPen) of \(atPenOf), \(atEnd) at the end"
    }
}
