/// #1453: finds a song's item in the phone's music library, and whether it has a picture. The app
/// reads MediaPlayer behind `OwnCoverItems`; the rules are here, so they test with a fake library.

/// A song to look up: its library ID, its `LibraryKey` and its title.
public struct OwnCoverSong: Equatable, Sendable {
    public let id: String, key: String, title: String
    public init(id: String, key: String, title: String) { self.id = id; self.key = key; self.title = title }
}

/// One item of the phone's music library.
public struct OwnCoverItem: Equatable, Sendable {
    /// `key`: its `LibraryKey`. `album`: its album's persistent ID, 0 when it has none. `artwork`: it
    /// says that it has a picture, read with the item, so a large library needs no query per song.
    public let persistentID: UInt64, key: String, album: UInt64, artwork: Bool
    public init(persistentID: UInt64, key: String, album: UInt64, artwork: Bool) {
        self.persistentID = persistentID; self.key = key; self.album = album; self.artwork = artwork
    }
}

public protocol OwnCoverItems {
    func item(_ persistentID: UInt64) -> OwnCoverItem?
    func items(titled title: String) -> [OwnCoverItem]
    /// The whole library: only for many songs (`OwnCoverLookUp.oneByOne`).
    func all() -> [OwnCoverItem]
    /// iOS gives the item's picture. An item can have artwork and still give none.
    func opens(_ persistentID: UInt64) -> Bool
}

/// A song's item is the one with its ID, or else the only one with its title, artist and album.
/// One picture per album is opened before its songs get a cover, so a cover that iOS does not give
/// keeps the notes mark. Memory only.
public struct OwnCoverLookUp: Sendable {
    /// Up to this many songs are looked up one by one; for more, one read of the whole library.
    static let oneByOne = 200
    /// One look-up opens pictures for at most this long, in seconds. Later albums are given unopened.
    static let openFor = 2.0

    enum Match: Sendable { case byID, byName, none }
    private struct Answer: Sendable { var match: Match, artwork = false, album: UInt64 = 0, cover: UInt64? = nil }
    private var answers: [String: Answer] = [:]
    /// Whether an album's picture opened, by album ID (a song with no album: by its own).
    private var albums: [UInt64: Bool] = [:]
    private var seconds = 0.0

    public init() {}

    /// The persistent ID of each song's item that has a picture, by song ID.
    public mutating func find(_ songs: [OwnCoverSong], in items: some OwnCoverItems, now: () -> Double) -> [String: UInt64] {
        let new = songs.filter { answers[$0.id] == nil }, start = now()
        if !new.isEmpty {
            let (byID, byKey) = new.count > Self.oneByOne ? Self.indexed(items.all()) : (nil, [:])
            func match(_ song: OwnCoverSong) -> (OwnCoverItem, Match)? {
                if let pid = LibraryCover.persistentID(musicKitID: song.id),
                   let item = byID.map({ $0[pid] }) ?? items.item(pid) { return (item, .byID) }
                // Two items with the same key: no cover, never a wrong one.
                let named = byID == nil ? items.items(titled: song.title).filter { $0.key == song.key } : byKey[song.key] ?? []
                return named.count == 1 ? (named[0], .byName) : nil
            }
            let found = new.map { ($0, match($0)) }, opening = now()
            for (song, hit) in found {
                guard let (item, how) = hit else { answers[song.id] = Answer(match: .none); continue }
                let album = item.album == 0 ? item.persistentID : item.album
                var answer = Answer(match: how, artwork: item.artwork, album: album)
                if answer.artwork {
                    if albums[album] == nil && now() - opening < Self.openFor { albums[album] = items.opens(item.persistentID) }
                    if albums[album] != false { answer.cover = item.persistentID }
                }
                answers[song.id] = answer
            }
            seconds += now() - start
        }
        return songs.reduce(into: [:]) { found, song in found[song.id] = answers[song.id]?.cover }
    }

    private static func indexed(_ all: [OwnCoverItem]) -> ([UInt64: OwnCoverItem]?, [String: [OwnCoverItem]]) {
        (Dictionary(all.map { ($0.persistentID, $0) }, uniquingKeysWith: { a, _ in a }), Dictionary(grouping: all, by: \.key))
    }

    /// The library changed: every song is looked up again, and an album whose picture did not open too.
    public mutating func forget() {
        answers = [:]
        albums = albums.filter(\.value)
        seconds = 0
    }

    /// The play log line: counts and ms only. `check`: songs that do have a server cover, which show
    /// that the IDs match and that iOS gives pictures, also on a phone with no own files.
    public func line(check: [OwnCoverSong], in items: some OwnCoverItems) -> String {
        func count(_ match: Match) -> Int { answers.values.count { $0.match == match } }
        let hits = check.compactMap { LibraryCover.persistentID(musicKitID: $0.id).flatMap(items.item) }
        let withArt = Set(answers.values.filter(\.artwork).map(\.album))
        return "own covers \(answers.values.count { $0.cover != nil }): no server cover \(answers.count), by ID \(count(.byID)), "
            + "by name \(count(.byName)), not found \(count(.none)), with artwork \(answers.values.count(where: \.artwork)), "
            + "albums opened \(withArt.count { albums[$0] == true }) of \(withArt.count { albums[$0] != nil }), "
            + "not opened yet \(withArt.count { albums[$0] == nil }); "
            + "check by ID \(hits.count) of \(check.count), pictures \(hits.count { items.opens($0.persistentID) }); "
            + "read \(Int((seconds * 1000).rounded())) ms"
    }
}
