// MusicKit's request types are not Sendable in the macOS 15 SDK; this file uses them only on
// the main actor (as AppleMusicReads.swift, whose catalog reads moved here unchanged).
import ClasifyCore
import Foundation
@preconcurrency import MusicKit

/// The catalog reads of `AppleMusicReads`: an artist's popular songs, the albums and artists
/// from outside the library, and the catalog search step that both use.
extension AppleMusicReads {
    // MARK: An artist's popular songs (CLA-259)

    /// The popular songs of an artist (`Playlist.popularArtistID`) from the catalog: one of its
    /// own songs' catalog ID (play parameters, or else an ISRC read), that catalog song's artist
    /// with the same name (case and accents aside), then that artist's top songs that can play.
    /// A catalog read only; nothing is added to the library. When a step fails, finds nothing or
    /// no name matches: the artist's own songs, and the play log says which step. The result is
    /// kept, so the list screen and the player's queue are the same songs. nil when the artist's
    /// own songs can't be read.
    static func popularArtist(_ id: String) async -> [Song]? {
        guard let base = ClasifyCore.Playlist.popularArtistBase(id), let own = await songs(for: base) else { return nil }
        let songs = try? await popularArtists.value(id) {
            do {
                return try await catalogTopSongs(of: own, name: artistName(base))
            } catch {
                if !(error is AppleMusicReadError) { PlayLog.shared.add("popular artist: catalog read failed, own songs") }
                return own
            }
        }
        popularOrder.removeAll { $0 == id }
        popularOrder.append(id)
        if popularOrder.count > popularLimit { popularArtists.forget(popularOrder.removeFirst()) }
        return songs ?? own
    }

    /// The popular lists read, by ID. Memory only; at most `popularLimit` of them, the least
    /// recently opened out first. `forgetLibrary` (a library read again, log out) clears them.
    static let popularArtists = SharedReads<String, [Song]>()
    static var popularOrder: [String] = []
    static let popularLimit = 20

    /// Forgets one popular list, so its next read asks the catalog again (a reread).
    static func forgetPopularArtist(_ id: String) {
        popularArtists.forget(id)
        popularOrder.removeAll { $0 == id }
    }

    /// The name of artist row `id`: an outside artist's own, or a library artist's from `artists()`.
    private static func artistName(_ id: String) async -> String? {
        if let name = ClasifyCore.Playlist.outsideArtistName(id) { return name }
        if artistNames[id] == nil { _ = try? await artists() }
        return artistNames[id]
    }

    /// The catalog top songs of the artist `name`, found through `own`, its songs. Tries the
    /// first three songs with a catalog ID, as one song can be a feature of another artist.
    /// Throws when no step finds the artist or it has no playable top songs.
    private static func catalogTopSongs(of own: [Song], name: String?) async throws -> [Song] {
        let started = ContinuousClock.now
        guard let name else {
            PlayLog.shared.add("popular artist: no artist name, own songs")
            throw AppleMusicReadError.missing
        }
        var how = "play parameters"
        var ids = Array(own.lazy.compactMap { Self.catalogID($0) }.prefix(3))
        var isrcFound: Int?
        if ids.isEmpty, let isrc = own.lazy.compactMap({ $0.isrc }).first(where: { !$0.isEmpty }) {
            how = "ISRC"
            // CLA-301 (Codex on #846): a failed ISRC read is a miss, so the search still runs.
            let found = await isrcRead(isrc)
            isrcFound = found?.count
            ids = (found ?? []).prefix(1).map(\.id.rawValue)
        }
        if ids.isEmpty {  // CLA-301: why, then the catalog search
            PlayLog.shared.add("popular artist: no catalog song ID (\(own.count) songs): " + missingReason(own, isrcFound: isrcFound))
            how = "search"
            if let first = own.first { ids = Array(await searchIDs(for: first, album: false, line: "popular artist").prefix(3)) }
        }
        guard !ids.isEmpty else { throw AppleMusicReadError.missing }
        for id in ids {
            var request = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID(id))
            request.properties = [.artists]
            guard let artist = try await request.response().items.first?.artists?
                .first(where: { ClasifyCore.Playlist.isOutsideArtist(name, $0.name) }) else { continue }  // same name compare
            let top = try await artist.with([.topSongs]).topSongs.map(Array.init) ?? []
            let playable = top.filter { $0.playParameters != nil }
            PlayLog.shared.add("popular artist: catalog ID from \(how), \(playable.count) songs (\(top.count - playable.count) "
                + "can't play), \(PlayLog.ms(since: started)) ms")
            guard !playable.isEmpty else { throw AppleMusicReadError.noList }
            return playable
        }
        PlayLog.shared.add("popular artist: catalog ID from \(how), no artist with the name, own songs")
        throw AppleMusicReadError.missing
    }

    // MARK: Albums and artists from outside the library (CLA-250)

    /// Step E: the songs of an artist that only playlist songs have (`Playlist.outsideArtistID`):
    /// the All list's songs whose artist or album artist has its name (`Playlist.isOutsideArtist`),
    /// in `Track.artistOrder`,
    /// as the core's `outsideArtistSongs` orders them. The list screen and the player's queue
    /// both use this, so they match. nil when the All list can't be read.
    static func outsideArtist(_ id: String) async -> [Song]? {
        let started = ContinuousClock.now  // song-start stall (log only)
        guard let name = ClasifyCore.Playlist.outsideArtistName(id), let all = await mergedAll() else { return nil }
        let allMs = PlayLog.ms(since: started)
        let ordering = ContinuousClock.now
        // Song-start stall: the kept keys, not a second key pass over the whole list.
        let ordered = OutsideArtistPick.pick(name: name, keys: all.keys).map { all.songs[$0] }
        // Counts and times only, never the name.
        PlayLog.shared.add("outside artist songs: \(ordered.count) of \(all.songs.count), all list \(allMs) ms, "
            + "order \(PlayLog.ms(since: ordering)) ms")
        return ordered
    }

    /// The songs of an album that only playlist songs have (its ID is its title and artist,
    /// `track`): the whole album from the catalog, read once at its first open and kept for the
    /// session in memory, so the list and the queue are the same songs. When the catalog read
    /// fails, or no song leads to a catalog album with the same title, the playlist songs that
    /// the All list has, in disc and track order; that result is kept too (Codex on #757), so a
    /// later catalog read can't give the queue songs the screen doesn't show. nil when the All
    /// list can't be read.
    static func outsideAlbum(_ id: String) async -> [Song]? {
        guard let all = await albumsAllSongs() else { return nil }
        // CLA-333: an ID of the form before it (title and artist line), saved in a resume spot
        // or open on screen, finds the songs of the album it moved to (`OutsideAlbum.songs`).
        var keys = all.map { track($0) }
        var places = ClasifyCore.OutsideAlbum.songs(of: id, in: keys)
        let titled = places.isEmpty ? ClasifyCore.OutsideAlbum.sameTitle(id, in: keys) : []
        if !titled.isEmpty {
            // CTO on #916: a picture-key ID saved in an earlier run (a resume spot), read before
            // this run knows any catalog cover. Only the songs with its title get their catalog
            // covers (one small read), which fixes their keys; then the ID is looked up again.
            // The songs that still have no picture (their read failed) stand in for the album;
            // one that got another picture is another release (Codex on #916).
            _ = await tracks(titled.map { all[$0] })
            keys = all.map { track($0) }
            let found = ClasifyCore.OutsideAlbum.songs(of: id, in: keys).count
            places = ClasifyCore.OutsideAlbum.afterCoverRead(id, in: keys)
            PlayLog.shared.add("outside album: picture ID not known yet, \(titled.count) songs with its title, "
                + (found > 0 ? "\(found) songs found" : "\(places.count) with no picture stand in"))
        }
        let known = inOrder(places.map { all[$0] })
        guard !known.isEmpty else { return [] }
        // CLA-340 (Codex on #917): the known songs with the owned songs that join them by artist
        // line (no usable picture), as the album's entry shows them, for when the catalog fails.
        let withJoined = inOrder(known + ClasifyCore.OutsideAlbum.joinedByLine(places, in: keys).map { all[$0] })
        let songs = try? await catalogAlbums.value(id) {
            do {
                return try await catalogAlbum(of: known)
            } catch {
                PlayLog.shared.add("outside album: the \(known.count) known songs, no catalog album")
                return withJoined
            }
        }
        return songs ?? withJoined
    }

    /// #1340: the songs that the albums from outside the library come from, as the store's
    /// `albumsAllTracks`: the merged All list, then the Favorite Songs songs that it does not
    /// have (same song ID = the same song). Favorite Songs is the shared playlist read. When it
    /// can't be read: the All list alone, as before. nil when the All list can't be read.
    private static func albumsAllSongs() async -> [Song]? {
        guard let all = await allSongs() else { return nil }
        guard let lists = try? await libraryPlaylists(), let favorites = FavoritesPlaylist.find(lists, name: \.name),
              let songs = try? await self.songs(ofPlaylist: AppleMusicID.playlist(favorites.id), playlist: favorites),
              !songs.isEmpty
        else { return all }
        let ids = Set(all.map(\.id))
        return all + songs.filter { !ids.contains($0.id) }
    }

    /// The catalog albums read for `outsideAlbum`, by album ID. Memory only.
    private static let catalogAlbums = SharedReads<String, [Song]>()

    /// Forgets the outside albums read, so the next open reads the catalog again (log out).
    static func forgetOutsideAlbums() {
        catalogAlbums.forgetAll()
        catalogSongs.forgetAll()
        outsideKeys.forgetAll()  // CLA-333: the picture keys fixed for the last account
        forgetMerged()  // song-start stall: its keys came from the old picture keys
    }

    /// CLA-320: the catalog songs that the outside album reads gave in this session, for the
    /// library add (`AppleMusicLibraryWriter`). Memory only.
    static var catalogSongs = KnownCatalogSongs<Song>()

    /// Forgets one outside album's read, so its next read asks the catalog again (a reread).
    static func forgetOutsideAlbum(_ id: String) { catalogAlbums.forget(id) }

    /// The catalog album of `known`, songs of one album: one song's catalog ID (its play
    /// parameters, or an ISRC read), that song's albums, then the album with its songs. Songs
    /// that can't play (no play parameters) are left out. Only a release with the same title
    /// counts, never another release of the song (Codex on #757: a best-of in place of the album).
    /// Throws with the step that failed, which the play log gets (no ID, no name).
    private static func catalogAlbum(of known: [Song]) async throws -> [Song] {
        let started = ContinuousClock.now
        let title = known[0].albumTitle?.lowercased()
        var how = "play parameters"
        var id = known.lazy.compactMap { Self.catalogID($0) }.first
        var isrcFound: Int?, isrcSame: Int?
        if id == nil, let isrc = known.lazy.compactMap({ $0.isrc }).first(where: { !$0.isEmpty }) {
            how = "ISRC"
            // CLA-301 (Codex on #846): a failed ISRC read is a miss, so the search still runs.
            let found = await isrcRead(isrc)
            let same = (found ?? []).filter { $0.albumTitle?.lowercased() == title }
            isrcFound = found?.count; isrcSame = found == nil ? nil : same.count
            id = same.first?.id.rawValue
        }
        if id == nil {  // CLA-301: why, then the catalog search
            PlayLog.shared.add("outside album: no catalog song ID (\(known.count) songs): "
                + missingReason(known, isrcFound: isrcFound, isrcSameTitle: isrcSame))
            how = "search"
            id = await searchIDs(for: known[0], album: true, line: "outside album").first
        }
        guard let id else { throw AppleMusicReadError.missing }
        var request = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID(id))
        request.properties = [.albums]
        guard let song = try await request.response().items.first,
              let album = song.albums?.first(where: { $0.title.lowercased() == title }) else {
            PlayLog.shared.add("outside album: catalog ID from \(how), no catalog album")
            throw AppleMusicReadError.missing
        }
        let songs = try await Self.songs(in: album.with([.tracks]).tracks)
        let playable = songs.filter { $0.playParameters != nil }
        PlayLog.shared.add("outside album: catalog ID from \(how), \(playable.count) songs (\(songs.count - playable.count) "
            + "can't play), \(known.count) known, \(PlayLog.ms(since: started)) ms")
        guard !playable.isEmpty else { throw AppleMusicReadError.noList }
        catalogSongs.keep(playable) { $0.id.rawValue }  // CLA-320
        return playable
    }

    // MARK: The catalog search step (CLA-301)

    /// CLA-301: why the play parameters and the ISRC gave no catalog ID, for the play log: the
    /// key names of the first song's play parameters (no values), how many songs have an ISRC,
    /// and what the ISRC read found. No names, no IDs.
    private static func missingReason(_ songs: [Song], isrcFound: Int?, isrcSameTitle: Int? = nil) -> String {
        var keys = "none"
        if let params = songs.first?.playParameters, let data = try? JSONEncoder().encode(params),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            keys = json.keys.sorted().joined(separator: ",")
        }
        let isrcs = songs.filter { !($0.isrc ?? "").isEmpty }.count
        var line = "params keys \(keys); isrc \(isrcs) of \(songs.count); "
        line += isrcFound.map { "ISRC read \($0) found" } ?? (isrcs > 0 ? "ISRC read failed" : "no ISRC read")
        if let isrcSameTitle { line += ", \(isrcSameTitle) same album title" }
        return line
    }

    /// CLA-301: the catalog songs with ISRC `isrc`, or nil when the read fails (its error type
    /// goes to the play log).
    private static func isrcRead(_ isrc: String) async -> [Song]? {
        do {
            return Array(try await MusicCatalogResourceRequest<Song>(matching: \.isrc, equalTo: isrc).response().items)
        } catch {
            PlayLog.shared.add("ISRC read failed (\(type(of: error)))")
            return nil
        }
    }

    /// CLA-301: the last step: one catalog search for `song` by its title and artist, and the
    /// catalog IDs of the results that are the same song (`CatalogSearchMatch`), with `album`
    /// also the same album title. Empty when none is: never the first result as is. A failed
    /// search logs its error type and gives nothing, so the caller keeps the own songs.
    private static func searchIDs(for song: Song, album: Bool, line: String) async -> [String] {
        let search: CatalogSearch
        do {
            search = try await searchSame(for: song, album: album)
        } catch {
            PlayLog.shared.add("\(line): catalog search failed (\(type(of: error))), own songs")
            return []
        }
        if search.same.isEmpty { PlayLog.shared.add("\(line): catalog ID from search, no same song (\(search.found) found), own songs") }
        return search.same.map(\.id.rawValue)
    }

    /// One catalog search's result: how many songs it found, how many of them have the same
    /// title and artist, and the same songs (with `album`, also the same album title), in order.
    struct CatalogSearch {
        let found: Int
        let sameTitleArtist: Int
        let same: [Song]
    }

    /// CLA-302 round 3 (and the core of `searchIDs`, CLA-301): one catalog search for `song` by
    /// its title and artist (`CatalogSearchMatch.term`), at most 10 songs, and the results that
    /// are the same song (`CatalogSearchMatch.same`), never the first result as is. With
    /// `album`, also the same album title. Throws when the search fails.
    static func searchSame(for song: Song, album: Bool) async throws -> CatalogSearch {
        var request = MusicCatalogSearchRequest(term: CatalogSearchMatch.term(title: song.title, artist: song.artistName), types: [Song.self])
        request.limit = 10
        let found = Array(try await request.response().songs)
        let plain = found.map { CatalogSearchMatch.Found(title: $0.title, artist: $0.artistName, album: $0.albumTitle) }
        let byName = CatalogSearchMatch.same(title: song.title, artist: song.artistName, in: plain)
        let same = album
            ? CatalogSearchMatch.same(title: song.title, artist: song.artistName, album: song.albumTitle ?? "", in: plain)
            : byName
        return CatalogSearch(found: found.count, sameTitleArtist: byName.count, same: same.map { found[$0] })
    }
}
