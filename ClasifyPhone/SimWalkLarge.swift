#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import Foundation

/// #1425: the walk's large library: 1,000 albums of 10 songs and a playlist of 50 songs that the
/// library does not have. Its first reads give the names first (`Features.listFirst`), through the
/// real `ListFirst` and `CatalogCoverReader`, as `AppleMusicLibrary` runs them. The covers come from
/// a catalog that answers late: only when the walk lets it, so each step knows what has landed.
@MainActor final class SimWalkLarge {
    static let albums = 1_000, perAlbum = 10, outside = 50
    static let playlist = "applemusic:playlist:swl", prefix = "applemusic:song:"
    let catalog = Catalog()
    let listFirst = ListFirst()
    private let reader = CatalogCoverReader()
    private var reads: [String: Task<[Track]?, Never>] = [:]

    /// Holds each ask until the walk lets one go (`release`) or all of them (`open`).
    @MainActor final class Catalog {
        private var waiting: [CheckedContinuation<Void, Never>] = [], isOpen = false
        var isAsked: Bool { !waiting.isEmpty }

        func ask(_ keys: [CatalogKey]) async -> CatalogAnswer {
            if !isOpen { await withCheckedContinuation { waiting.append($0) } }
            return CatalogAnswer(songs: keys.compactMap { key in
                guard case .id(let id) = key, let n = Int(id) else { return nil }
                return CatalogSong(id: id, isrc: nil, album: nil, cover: SimWalkLarge.cover(n))
            }, complete: true)
        }
        func release() { if !waiting.isEmpty { waiting.removeFirst().resume() } }
        func open() {
            isOpen = true
            waiting.forEach { $0.resume() }
            waiting = []
        }
    }

    /// Song `n`'s album. The even albums come first in the read and the odd ones after them, so the
    /// first covers are those of every second row of Albums.
    static func album(_ n: Int) -> Int {
        let a = n / perAlbum
        return a >= albums ? a : a < albums / 2 ? a * 2 : (a - albums / 2) * 2 + 1
    }
    static func cover(_ n: Int) -> CatalogCover {
        CatalogCover(small: SimWalk.cover(1_000 + album(n), 300), large: SimWalk.cover(1_000 + album(n), 640))
    }

    /// #1510: 60 titles that start with a number, then 400 a letter; every third one is long.
    private static func title(_ n: Int) -> String {
        let start = n < 60 ? String(format: "%02d", n) : String(UnicodeScalar(65 + UInt8(min(n / 400, 25))))
        return start + String(format: " Song %05d", n) + (n % 3 == 0 ? " with a long name that does not fit the row" : "")
    }
    /// The songs with no cover yet. A playlist song's album takes its ID from its cover, as in the app.
    private static func songs(_ numbers: Range<Int>) -> [Track] {
        numbers.map { n in
            let a = album(n), own = a < albums, name = String(format: own ? "Large Album %04d" : "Single %04d", a)
            let artist = "Large Artist \(a % 70)"
            return Track(id: prefix + "\(n)", title: title(n), artist: artist, duration: 200,
                         album: Album(id: "applemusic:album:" + (own ? "swl\(a)" : name + "\u{1F}" + artist), name: name, artist: artist),
                         number: n % perAlbum + 1, coverUnknown: true)
        }
    }
    static let own = songs(0..<albums * perAlbum), others = songs(albums * perAlbum..<albums * perAlbum + outside)

    private static func covered(_ songs: [Track], _ covers: [String: CatalogCover]) -> [Track] {
        songs.map { song in
            guard let cover = covers[String(song.id.dropFirst(prefix.count))] else { return song }
            var t = song
            t.coverID = cover.small; t.largeCoverID = cover.large; t.coverUnknown = false
            if let id = t.album?.id, id.contains("\u{1F}") { t.album?.id = id + "\u{1F}" + cover.small }
            return t
        }
    }

    private func made(_ songs: [Track], early: ListFirst.Early? = nil) async -> [Track] {
        let wanted = songs.map { song in
            let id = String(song.id.dropFirst(Self.prefix.count))
            return CatalogCoverReader.Song(id: id, album: song.album?.name, key: .id(id))
        }
        let now = Dependencies.live.now()
        guard let early else {
            return Self.covered(songs, await reader.covers(for: wanted, saved: { _ in nil }, now: now, ask: catalog.ask).covers)
        }
        let read = await reader.coversEarly(for: wanted, saved: { _ in nil }, now: now, wanted: early.wanted, ask: { [catalog] in
            await early.turn()
            return await catalog.ask($0)
        }, land: early.found)
        early.rest = read.rest
        return Self.covered(songs, read.covers.covers)
    }

    /// The first read of a list, names first, shared by the asks that come together.
    private func first(_ list: String, _ songs: [Track], own: [Track] = [], after: String? = nil) async -> [Track]? {
        if let read = reads[list] { return await read.value }
        let read = Task { () -> [Track]? in
            try? await listFirst.read(list, prefix: Self.prefix, whole: list != Playlist.libraryID, after: after, names: { early in
                Track.titleOrder(own + (await self.made(songs, early: early)))
            }, full: {
                Track.titleOrder(await self.made(own + songs))
            }, settled: { tracks in self.reads[list] = Task { tracks } })
        }
        reads[list] = read
        return await read.value
    }

    func playlists() -> [Playlist] { [Playlist(id: Self.playlist, name: "Large List", tracks: [], trackCount: Self.outside)] }

    func tracks(of id: String) async -> [Track]? {
        switch id {
        case Playlist.libraryID: return await first(id, Self.own)
        case Playlist.allSongsID:
            _ = await tracks(of: Playlist.libraryID)
            return await first(id, Self.others, own: Self.own, after: Playlist.libraryID)
        case Self.playlist: return await first(id, Self.others)
        default:
            guard Album.isID(id) else { return Playlist.isArtistID(id) || id == Playlist.likedSongsID ? [] : await tracks(of: Playlist.libraryID) }
            return Album.songs(id, in: await tracks(of: Playlist.allSongsID) ?? [])
        }
    }

    /// As `AppleMusicLibrary.logOut`.
    func logOut() {
        reader.forget()
        listFirst.forget()
        reads = [:]
    }
}

/// #1425: the names first with the switch on, at 10,000 songs: Albums, a turn, Cover Flow, Songs, a
/// song that starts, and a sign-out (another Apple Account, the iPhone's only one) while covers land.
/// Steps "large …": no row and no selection moves, the player gets no second load, and nothing of the
/// old account comes back. The stills are "large-…".
extension SimWalkRun {
    /// phone.yml ends the app 300 s after its start: this part begins only with time for it.
    static let largeLatest = 200.0, largeShotLatest = 250.0

    func large() async {
        guard elapsed < Self.largeLatest else {
            return PlayLog.shared.add("simwalk large: NOT RUN, the walk took \(Int(elapsed)) s")
        }
        let all = Playlist.allSongsID
        let first = await account(SimWalkLarge())
        step("large names, no cover", first && s.albumCovers.isEmpty)

        // Albums: the square, then the first covers; the names stay.
        step("large albums", await open({ $0 == .albums }, { $0 == .albums }))
        for _ in 0..<2 { send(.wheel(1)); await wait(0.12) }
        let rows = s.rows(for: s.top), top = s.top
        step("large square", await until(2) { self.half == [nil] })
        await largeShot("large-albums-names")
        catalog?.release()
        step("large first covers", await until(10) { self.s.albumCovers.count == 100 && self.half?.first != .some(nil) })
        let own = half
        step("large rows stay", s.rows(for: s.top) == rows && s.top == top)
        await largeShot("large-albums-part")
        // The next album's cover is still on its way: the square, never the last cover. And back.
        send(.wheel(1))
        step("large turn to the square", await until(2) { self.half == [nil] })
        await largeShot("large-albums-turn")
        send(.wheel(-1))
        step("large turn back to the cover", await until(2) { self.half == own })
        step("large albums back", await backToMain())

        // Cover Flow: the strip keeps its place when covers land.
        step("large cover flow", await open({ $0 == .coverFlow }, { $0 == .coverFlow }))
        step("large cover flow shows", await until(6) { !self.s.top.loading })
        for _ in 0..<5 { send(.wheel(1)); await wait(0.1) }
        await wait(0.5)
        let strip = s.rows(for: s.top), place = s.top.sel
        catalog?.release()
        step("large cover flow covers", await until(10) { self.s.albumCovers.count > 100 })
        step("large cover flow stays", s.rows(for: s.top) == strip && s.top.sel == place)
        await wait(0.8)
        await largeShot("large-flow-part")
        step("large cover flow back", await backToMain())

        // Songs, and a song that starts while covers land: the list and the player's queue stay.
        step("large songs", await open({ $0 == .songs }, { if case .tracks = $0 { true } else { false } }))
        step("large songs names", await until(10) { !self.s.top.loading && self.s.rows(for: self.s.top).count >= SimWalkLarge.own.count })
        for _ in 0..<3 { send(.wheel(1)); await wait(0.1) }
        let songs = s.rows(for: s.top), list = s.top
        send(.select)
        step("large song starts", await until(5) { self.s.top.screen == .now && self.s.current != nil && !self.s.loadPending })
        let song = s.current, loads = SimWalkPlayer.loads, load = s.playGen
        catalog?.open()
        step("large all covers in", await until(30) { self.s.tracks(in: all).count > 0 && !self.s.tracks(in: all).contains(where: \.coverUnknown) })
        step("large queue stays", s.current == song && s.isPlaying && s.playGen == load && SimWalkPlayer.loads == loads)
        step("large songs stay", s.stack.dropLast().last == list && s.rows(for: list) == songs)
        await largeShot("large-song-playing")
        step("large songs back", await backToMain())

        // Another account's large library; then a sign-out between two parts of its covers.
        let second = await account(SimWalkLarge())
        step("large again", second && s.current == nil && s.albumCovers.isEmpty)
        catalog?.release()
        step("large again first covers", await until(10) { self.s.albumCovers.count == 100 })
        let old = catalog
        let small = await account(nil)
        old?.open()
        await wait(1.5)
        step("large sign-out", small && s.albums.count == SimWalkLibrary.albums && s.top.screen == .main && s.current == nil
             && !s.albums.contains { $0.name.hasPrefix("Large") })
        await largeShot("large-signed-out")
    }

    private var catalog: SimWalkLarge.Catalog? { SimWalkLibrary.large?.catalog }
    /// The covers of the half screen: nil for the empty square.
    private var half: [String?]? { s.mainArt.isEmpty ? nil : s.mainArt.map(\.coverID) }

    /// The phone's Apple Account changes, and `library` (nil: the small one) is the new account's.
    /// True when the main menu shows and its albums are in.
    private func account(_ library: SimWalkLarge?) async -> Bool {
        library?.listFirst.isOn = s.features.listFirst
        library?.listFirst.wanted = { [weak store] in store?.state.coversWantedFirst ?? [] }
        library?.listFirst.land = { [weak store] in store?.land($0) }
        send(.accountChanged)  // the old library logs out here; the new one is read after it
        SimWalkLibrary.large = library
        let albums = library == nil ? SimWalkLibrary.albums : SimWalkLarge.albums
        return await until(20) { self.s.signedIn && self.s.top.screen == .main && self.s.albums.count == albums && self.s.playlistsLoaded }
    }

    private func largeShot(_ name: String) async {
        guard elapsed < Self.largeShotLatest else { return PlayLog.shared.add("simwalk large: no still \(name), \(Int(elapsed)) s") }
        await shot(name)
    }
}
#endif
