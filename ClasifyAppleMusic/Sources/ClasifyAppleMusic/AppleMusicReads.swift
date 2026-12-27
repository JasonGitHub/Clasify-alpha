// MusicKit's request types are not Sendable in the macOS 15 SDK; this file uses them only on
// the main actor. `Song`, `Artwork`, `PlayParameters` and `MusicItemID` are Sendable in the CI
// SDKs (Xcode 16.4, probe on #1095), so songs are made off the main thread (way A, PR 3).
import ClasifyCore
import Foundation
@preconcurrency import MusicKit

/// MusicKit reads that the player and the library share, so the two always agree (CLA-103).
/// Read-only: nothing here changes the library.
@MainActor
public enum AppleMusicReads {
    /// Library covers for songs with no usable MusicKit cover (the Mac: `AppleMusicArt`). The
    /// app sets it once at launch, before the store exists, so before any read.
    public static var covers: any LibraryCovers = NoLibraryCovers()

    /// A song from the user's library, or else from the catalog. nil for an unknown ID, or a
    /// song that neither read found. Throws the first read's error when no read found it and a
    /// read failed, so "not found" and "could not read" stay apart (library sync fix A).
    static func song(_ id: String) async throws -> Song? {
        guard let itemID = AppleMusicID.itemID(id, prefix: AppleMusicID.songPrefix) else { return nil }
        var library = MusicLibraryRequest<Song>()
        library.filter(matching: \.id, equalTo: itemID)
        var failure: (any Error)?
        do {
            if let song = try await library.response().items.first { return song }
        } catch {
            failure = error
        }
        let catalog = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: itemID)
        do {
            if let song = try await catalog.response().items.first { return song }
        } catch {
            failure = failure ?? error
        }
        if let failure { throw failure }
        return nil
    }

    /// The catalog ID of a library song, or nil. MusicKit keeps it only in the play
    /// parameters, which are opaque but Codable. Their JSON has "catalogId", as in the Apple
    /// Music API (not checked on a Mac).
    static func catalogID(_ song: Song) -> String? { catalogID(song, found: foundCatalogIDs) }

    /// `catalogID(_:)` with a copy of `foundCatalogIDs`, off the main thread.
    nonisolated static func catalogID(_ song: Song, found: [MusicItemID: String]) -> String? {
        guard let params = song.playParameters, let data = try? JSONEncoder().encode(params),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["catalogId"] as? String
        else { return found[song.id] }  // else from an ISRC read, if one matched its album title
        return id
    }

    /// A library playlist by its store ID, or "Favorite Songs" for `Playlist.likedSongsID`.
    /// nil when there is no such playlist. Throws when the read fails.
    static func playlist(_ id: String) async throws -> MusicKit.Playlist? {
        if id == ClasifyCore.Playlist.likedSongsID {
            // Apple Music keeps favorited songs in a library playlist with one of these names
            // (CLA-200: Apple's names in 12 languages).
            let items = try await MusicLibraryRequest<MusicKit.Playlist>().response().items
            return FavoritesPlaylist.find(items, name: \.name)  // CLA-200
        }
        guard let itemID = AppleMusicID.itemID(id, prefix: AppleMusicID.playlistPrefix) else { return nil }
        var request = MusicLibraryRequest<MusicKit.Playlist>()
        request.filter(matching: \.id, equalTo: itemID)
        return try await request.response().items.first
    }

    /// CLA-352 (log only): the songs of the last merged Songs list that only a playlist has (not
    /// in the library's Songs list), for the play log's queue kinds (`QueueKinds`). Safe under
    /// strict concurrency: `AppleMusicReads` is `@MainActor`, so this is main-actor state; only
    /// the merged list's build (`buildAll`) writes it and only `AppleMusicPlayer` (also
    /// `@MainActor`) reads it. It keeps the last merged read, so a later queue of another list
    /// (Liked, an album) is checked against it too: a song of that list that only a playlist has still shows lower case.
    static var playlistOnly: Set<MusicItemID> = []

    /// CLA-223: the Songs setting All: the Songs list's songs, then each library playlist's songs
    /// (not Favorite Songs, as the playlist list), each song once, by its store ID, then put in
    /// `Track.titleOrder`. The same list and order as `AppleMusicLibrary`'s, so Next and Prev
    /// follow the list on screen. The playlist list and each playlist's songs are the shared
    /// reads that the Songs screen and the read-ahead made (`libraryPlaylists`, `songs(ofPlaylist:)`),
    /// so a play start reads no playlist again. A playlist that can't be read is left out; nil
    /// when the Songs list or the playlist list can't be read. Kept until a read it came from is
    /// forgotten (song-start stall, `mergedAll`).
    static func allSongs() async -> [Song]? { await mergedAll()?.songs }

    /// Song-start stall (build 139): the merged All list with its keys, both in title order,
    /// kept for the generation of the reads it came from (`KeptMerge`), so a play or an open
    /// from an outside artist builds it once, not each time. Every forget of a read it came
    /// from bumps the generation (`forgetMerged`).
    struct MergedForPlay: Sendable {
        let songs: [Song]
        let keys: [ClasifyCore.Track]
        /// Every playlist read worked. A merge with a playlist left out is used but not kept,
        /// so the next ask reads that playlist again, as before (Codex on #1063).
        let complete: Bool
    }
    private static let mergedForPlay = KeptMerge<MergedForPlay>()
    private struct MergeFailed: Error {}

    /// A read that the merged All list came from was forgotten (a playlist, the playlist list,
    /// the library, a sign-out, a library add, the network back): the next ask builds it again.
    static func forgetMerged() { mergedForPlay.bump() }

    private static func mergedAll() async -> MergedForPlay? {
        let started = ContinuousClock.now
        guard let merged = try? await mergedForPlay.value(keep: { $0.complete }, build: buildAll) else { return nil }
        if merged.kept {  // song-start stall (log only): the kept list was used
            PlayLog.shared.add("merged songs for play: kept (generation \(mergedForPlay.generation)), "
                + "\(merged.value.songs.count) songs, \(PlayLog.ms(since: started)) ms")
        }
        return merged.value
    }

    /// The build of the merged All list. Throws when the Songs list or the playlist list can't
    /// be read, so nothing is kept.
    private static func buildAll() async throws -> MergedForPlay {
        let started = ContinuousClock.now  // song-start stall (log only): where the time goes
        guard let library = await songs(for: ClasifyCore.Playlist.songsID),
              let lists = try? await libraryPlaylists() else { throw MergeFailed() }
        let libraryMs = PlayLog.ms(since: started)
        let reading = ContinuousClock.now
        let reads = PlaylistReads()
        reads.lists = FavoritesPlaylist.withoutFavorites(lists, name: \.name)  // CLA-200
        await withTaskGroup(of: Void.self) { group in  // four at a time, as the album reads
            for i in reads.lists.indices {
                if i >= 4 { _ = await group.next() }
                group.addTask { @Sendable @MainActor in await reads.read(i) }
            }
        }
        let readsMs = PlayLog.ms(since: reading)
        let merging = ContinuousClock.now
        var steps = ReadSteps("play list", songs: library.count)  // read steps (log only)
        let all = step(&steps, "merge") {
            MergedSongs.merge(library: library, playlists: reads.lists.indices.map { reads.songs[$0] },
                              id: { AppleMusicID.song($0.id) })
        }
        step(&steps, "merge") { playlistOnly = Set(all[library.count...].map(\.id)) }  // CLA-352 (log only)
        PlayLog.shared.add("merged songs for play: \(library.count) library + \(all.count - library.count) from playlists, "  // CLA-230
            + "\(reads.songs.count) of \(reads.lists.count) playlists read")
        let mergeMs = PlayLog.ms(since: merging)
        let keying = ContinuousClock.now
        // Way A, PR 3: keys and order off the main thread (no covers: only the title counts).
        var off = ReadSteps("play list", songs: all.count)
        off.place = "off main"
        let base = outsideKeys, found = foundCatalogIDs, complete = reads.songs.count == reads.lists.count
        let (merged, keys) = await offMain(&off, "keys and order") {
            var keys = base
            let made = all.map { track($0, keys: &keys, found: found) }
            let order = MergedSongs.titleOrder(made)
            return (MergedForPlay(songs: order.map { all[$0] }, keys: order.map { made[$0] }, complete: complete), keys)
        }
        outsideKeys.take(keys, since: base)
        PlayLog.shared.add("merged songs for play times: songs \(libraryMs) ms, playlists \(readsMs) ms, merge \(mergeMs) ms, "
            + "keys and order \(PlayLog.ms(since: keying)) ms off main, all \(PlayLog.ms(since: started)) ms")
        steps.songs = all.count
        PlayLog.shared.add(steps.line)
        PlayLog.shared.add(off.line)
        return merged
    }

    /// The library's playlists, with every batch read, so a large library loses none. Read once
    /// and shared until `forgetPlaylists`. Throws when a read fails. The Playlists list and the
    /// merged Songs list both use it.
    static func libraryPlaylists() async throws -> [MusicKit.Playlist] {
        try await playlistList.value("") {
            // #1423: a time limit, as the album list has (`readLibrary`). At the limit the read
            // fails: Playlists shows "Can’t reach", `playlistList` drops the read, and the next ask
            // (Center, or a new open) reads again.
            let lists = try await limited(TimeLimit.playlistList, "library playlist list") {
                var batch = try await MusicLibraryRequest<MusicKit.Playlist>().response().items
                var lists = named("playlist list") { Array(batch) }
                while batch.hasNextBatch {
                    guard let next = try await batch.nextBatch() else { throw AppleMusicReadError.noList }
                    named("playlist list") { lists += next }
                    batch = next
                }
                return lists
            }
            // CLA-274: a list with a playlist that has no name is not ready yet: used, not kept.
            if !named("playlist list", { PlaylistReadCheck.keep(names: lists.map(\.name)) }) {
                PlayLog.shared.add("playlist list not kept: \(lists.filter { $0.name.isEmpty }.count) of \(lists.count) with no name")
                playlistList.forget("")
                forgetMerged()  // song-start stall: a merge from this list is not kept either
            }
            return lists
        }
    }

    /// The songs of library playlist `id` (its store ID), read once and shared until
    /// `forgetPlaylist` or `forgetPlaylists`: the Playlists screen, the merged Songs list and the
    /// player's merged queue use the same read. `playlist` saves the read by ID when the caller
    /// has it. Throws `AppleMusicReadError.missing` for a playlist that is not in the library.
    static func songs(ofPlaylist id: String, playlist: MusicKit.Playlist? = nil) async throws -> [Song] {
        try await playlistSongs.value(id) {
            // At its time limit the read fails and `playlistSongs` drops it, so the next ask reads again.
            guard let (found, songs) = try await playlistAndSongs(id, playlist: playlist) else { throw AppleMusicReadError.missing }
            // CLA-274: a read with no name or no songs (seen after an account switch, while the
            // library may still sync). Counts only, never the name or the ID.
            if found.name.isEmpty || songs.isEmpty {
                PlayLog.shared.add("playlist read with no name or no songs: \(found.name.isEmpty ? "no name" : "has name"), \(songs.count) songs")
            }
            // CLA-274: a playlist with no name is not ready yet; this read is used, not kept.
            if !PlaylistReadCheck.keep(name: found.name) { playlistSongs.forget(id); forgetMerged() }
            return songs
        }
    }

    /// The songs of a library playlist, or of "Favorite Songs" (`Playlist.likedSongsID`).
    static func songs(ofList id: String) async throws -> [Song] {
        // CLA-223: a library playlist's songs are the shared read, which the player's merged Songs
        // queue uses too. Throws `missing` for a playlist that is not in the library.
        guard id == ClasifyCore.Playlist.likedSongsID else { return try await songs(ofPlaylist: id) }
        // "Favorite Songs" is not in the playlist list, so it reads by itself. None yet: empty.
        return try await playlistAndSongs(id)?.songs ?? []
    }

    /// #1425: the songs of `playlists` that are not `known` (store IDs), each once, in order. Four
    /// playlists at a time. A playlist that can't be read is left out.
    static func songs(ofPlaylists playlists: [String], without known: Set<String>) async -> [Song] {
        let reads = SongsByPlaylist()
        await withTaskGroup(of: Void.self) { group in
            for (i, id) in playlists.enumerated() {
                if i >= 4 { _ = await group.next() }
                group.addTask { @Sendable @MainActor in reads.songs[i] = try? await songs(ofPlaylist: id) }
            }
        }
        var seen = known
        return playlists.indices.flatMap { reads.songs[$0] ?? [] }.filter { seen.insert(AppleMusicID.song($0.id)).inserted }
    }
    @MainActor private final class SongsByPlaylist { var songs: [Int: [Song]] = [:] }

    /// The playlist `id` (or `playlist`, when the caller has it) and its songs, with one time
    /// limit for both reads (#1423). nil when there is no such playlist. Throws when a read fails.
    static func playlistAndSongs(_ id: String, playlist: MusicKit.Playlist? = nil) async throws -> (playlist: MusicKit.Playlist, songs: [Song])? {
        try await limited(TimeLimit.playlistSongs, "library playlist songs") {
            let found: MusicKit.Playlist?
            if let playlist { found = playlist } else { found = try await Self.playlist(id) }
            guard let found else { return nil }
            return (found, try await Self.songs(of: found))
        }
    }

    /// CLA-223: the shared playlist reads (`libraryPlaylists`, `songs(ofPlaylist:)`).
    private static let playlistList = SharedReads<String, [MusicKit.Playlist]>()

    /// Repeat work (log only): when the player last showed a song playing (a new song or a
    /// Play), for the library change line: does a play move the library's change time?
    public static var lastPlayingAt: Date?

    /// Repeat work (log only): the library's playlists, every batch, with no kept read.
    private static func allPlaylistBatches() async throws -> [MusicKit.Playlist] {
        var batch = try await MusicLibraryRequest<MusicKit.Playlist>().response().items
        var lists = Array(batch)
        while batch.hasNextBatch {
            guard let next = try await batch.nextBatch() else { throw AppleMusicReadError.noList }
            lists += next
            batch = next
        }
        return lists
    }

    /// Repeat work (log only): before a library change forgets the playlist reads, one fresh
    /// read of the playlist list (every batch), compared with the kept one by ID and
    /// `lastModifiedDate`: did a playlist really change? One line, counts only.
    static func logPlaylistChange() {
        let kept = playlistList.kept("")
        Task { @MainActor in
            let old = try? await kept?.value
            let started = ContinuousClock.now
            // Every batch, as `libraryPlaylists`, so a playlist past the first is not "gone" (Codex on #1067).
            guard let new = try? await allPlaylistBatches() else {
                return PlayLog.shared.add("library change detail: playlist list read failed")
            }
            let line = LibraryChangeLine.playlists(
                old: old.map { $0.map { (id: $0.id.rawValue, modified: $0.lastModifiedDate) } },
                new: new.map { (id: $0.id.rawValue, modified: $0.lastModifiedDate) })
            PlayLog.shared.add("library change detail: \(line), read \(PlayLog.ms(since: started)) ms")
        }
    }
    private static let playlistSongs = SharedReads<String, [Song]>()

    /// Forgets the playlist list, and with `songs` each playlist's songs too, so the next read
    /// asks MusicKit again.
    static func forgetPlaylists(songs: Bool) {
        playlistList.forgetAll()
        if songs { playlistSongs.forgetAll() }
        forgetMerged()  // song-start stall
    }

    /// CLA-223: a song of the kept playlist reads, by store ID, or nil. The merged Songs queue
    /// comes from these reads, so its songs are found here even when the read by ID can't.
    static func playlistSong(_ id: String) async -> Song? {
        for songs in await playlistSongs.values() {
            if let song = songs.first(where: { AppleMusicID.song($0.id) == id }) { return song }
        }
        return nil
    }

    /// CLA-302: how many playlists' songs the kept reads hold now (for the play log).
    static func playlistReadCount() async -> Int { await playlistSongs.values().count }

    /// CLA-313: the songs that the iPhone's library add added in this session. Log out clears it.
    static var added = AddedThisSession()

    /// CLA-302: the song that the player's current entry plays, with its store ID (`storeID`).
    static var playing = PlayingEntry<Song>()

    /// Forgets the songs of playlist `id`, so the next read asks MusicKit again.
    static func forgetPlaylist(_ id: String) { playlistSongs.forget(id); forgetMerged() }

    /// All songs of a playlist, in order, with every batch read. Music videos are left out.
    /// Throws when a read fails, so a long list is never cut short.
    static func songs(of playlist: MusicKit.Playlist) async throws -> [Song] {
        let full = try await playlist.with([.tracks])
        return try await songs(in: full.tracks)
    }

    /// The songs of a track list, with every batch read. Music videos are left out. Throws
    /// `AppleMusicReadError.noList` when MusicKit gave no list, and a batch read's error.
    /// Not on the main actor (build 150 log: "reads:songs of a list" took 36 to 77.6 ms of one
    /// main step during a reread of all playlists): the batch reads, the copies and the filter
    /// run in this one task, in order, and the caller awaits the songs at the same point.
    nonisolated fileprivate static func songs(in first: MusicItemCollection<MusicKit.Track>?) async throws -> [Song] {
        guard var batch = first else { throw AppleMusicReadError.noList }
        var tracks = Array(batch)
        while batch.hasNextBatch {
            guard let next = try await batch.nextBatch() else { throw AppleMusicReadError.noList }
            tracks += next
            batch = next
        }
        return tracks.compactMap { track -> Song? in
            if case .song(let song) = track { song } else { nil }
        }
    }

    /// The songs that a store context plays: a playlist, "Favorite Songs", or an album
    /// (`applemusic:album:`, its library songs: `album(_:)`). nil when the context can't be read.
    static func songs(for context: String) async -> [Song]? {
        if context == ClasifyCore.Playlist.allSongsID { return await allSongs() }
        if ClasifyCore.Playlist.popularArtistBase(context) != nil { return await popularArtist(context) }  // CLA-259
        if ClasifyCore.Playlist.outsideArtistName(context) != nil { return await outsideArtist(context) }  // CLA-250 step E
        if context == ClasifyCore.Playlist.songsID || ClasifyCore.Playlist.isArtistID(context) {
            guard let library = try? await library(), let order = try? await order(of: context, in: library) else { return nil }
            let songs = library.albums.flatMap { $0.songs }
            return order.map { songs[$0] }
        }
        guard context.hasPrefix(AppleMusicID.albumPrefix) else {
            return try? await playlistAndSongs(context)?.songs
        }
        // CLA-250: an album that only playlist songs have (Albums with the Library setting All):
        // its ID is its title and artist (`track`), and its songs are those of the All list.
        if context.contains(AppleMusicID.nameKeySeparator) { return await outsideAlbum(context) }
        return try? await album(context)
    }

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
    private static let popularArtists = SharedReads<String, [Song]>()
    private static var popularOrder: [String] = []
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

    /// The library songs of album `albumID` (`applemusic:album:<MusicKit album ID>`), in disc
    /// and track order: the songs that the user has, as on an iPod (Jason, 11-14). Empty for an
    /// album that is not in the library now; throws when the library can't be read. The library
    /// list, the album screen and the player's queue are the same songs with the same IDs.
    static func album(_ albumID: String) async throws -> [Song] {
        try await libraryAlbums().first { $0.album.id == albumID }?.songs ?? []
    }

    /// One album of the library: the Albums screen's album (its MusicKit ID, title and album
    /// artist, so a compilation stays one album) and its library songs in disc and track order.
    typealias LibraryAlbum = (album: ClasifyCore.Album, songs: [Song])

    /// The albums of the library (`MusicLibraryRequest<Album>`, as the Music app's Library >
    /// Albums shows them), read once in this session and shared while the read runs. A failed
    /// read leaves and throws its error. `forgetLibrary` clears it.
    static func libraryAlbums() async throws -> [LibraryAlbum] {
        try await library().albums
    }

    /// The library read: its albums, and the orders of its songs (#1425: made once, off the main
    /// thread, and kept as long as the read, so they always belong to its songs).
    struct LibraryRead: Sendable { let albums: [LibraryAlbum], order: LibraryOrder }

    static func library() async throws -> LibraryRead {
        try await libraryRead.value {
            let albums = try await readLibrary()
            return LibraryRead(albums: albums, order: LibraryOrder {  // no covers: only the orders' fields count
                albums.flatMap { entry in
                    entry.songs.map {
                        ClasifyCore.Track(id: "", title: $0.title, artist: $0.artistName, duration: 0,
                                          album: entry.album, disc: $0.discNumber, number: $0.trackNumber)
                    }
                }
            })
        }
    }

    /// CLA-398: a read that failed, also at a time limit, is dropped, so the next open asks again.
    private static let libraryRead = KeptRead<LibraryRead>()

    /// Forgets the library read, so that the next read asks MusicKit again.
    static func forgetLibrary() {
        libraryRead.forget()
        forgetMerged()  // song-start stall: the Songs list came from this read
        artistNames = [:]
        popularArtists.forgetAll()  // CLA-259
        popularOrder = []
    }

    // MARK: Artists and Songs (card BN)

    /// The iPhone first run (CTO 21:00 UTC 12-17): the covers of the first `limit` library albums,
    /// for the tiles that write "Music" only, before the full song read ends. Plan C (CTO OK 19:18
    /// JST 12-18): on the iPhone a library album's own artwork is a `musicKit://` URL that
    /// `cover(_:)` does not take (build 130: 0 of 29), so the read takes the first `songLimit`
    /// library songs, one song per album (`FirstRunAlbum.onePerAlbum`), and asks the catalog for
    /// their covers in one read (`catalogCovers`, as the first read does): Apple's image server
    /// only, no new cover source. Each album has the first read's key (album name + album artist,
    /// `FirstRunAlbum.withLibraryArtists`), so a tile never shows it twice. Albums with no cover
    /// are left out. Read-only.
    /// CTO review of #1038: the songs read can hold only some of the albums of a large library, so
    /// the library's albums are also counted (the read of before, up to `limit`, no covers), for
    /// the play log (`FirstRunFlow.libraryAlbums`).
    static func firstRunCovers(limit: Int) async throws -> FirstRunSmallRead {
        let started = ContinuousClock.now
        async let counted = libraryAlbumArt(limit: limit)
        var request = MusicLibraryRequest<Song>()
        request.limit = FirstRunFlow.songLimit
        let items = Array(try await request.response().items)
        let read = PlayLog.ms(since: started)
        let library = await counted
        // Codex P2: each song keyed by its library album, as the first read keys it.
        let keyed = FirstRunAlbum.withLibraryArtists(items.map { ($0.albumTitle, $0.artistName) },
                                                     albums: (library ?? []).map { ($0.name, $0.artist) })
        let picked = FirstRunAlbum.onePerAlbum(keyed, limit: limit)
        let songs = picked.map { items[$0] }
        let catalog = await catalogCovers(songs).covers
        let albums = zip(picked, songs).compactMap { index, song -> FirstRunAlbum? in
            guard let small = (cover(song.artwork) ?? catalog[song.id])?.small else { return nil }
            return FirstRunAlbum(cover: small, name: keyed[index].album, artist: keyed[index].artist)
        }
        let places = library.map { FirstRunAlbum.placeCount(hasArt: $0.map { $0.art }, limit: limit) } ?? 0
        let counts = library.map { all in
            "\(all.count) (limit \(limit)), \(all.filter { $0.art }.count) with art, places for \(places)"
        }
        PlayLog.shared.add(firstRunArtLine(songs.map(\.artwork), covers: albums.count)
            + "; library albums \(counts ?? "not counted"); "
            + "\(items.count) songs read in \(read) ms, all in \(PlayLog.ms(since: started)) ms")
        return FirstRunSmallRead(albums: albums, libraryAlbums: places)
    }

    /// The library's first `limit` albums (one small read, no songs, no covers): each one's title
    /// and album artist (for the songs' keys) and whether MusicKit gives it an artwork. An album
    /// with no art (an upload or matched song with no picture) has `artwork == nil` and never
    /// gets a cover, so it gets no tile place. nil when the read fails.
    private static func libraryAlbumArt(limit: Int) async -> [(name: String, artist: String, art: Bool)]? {
        var request = MusicLibraryRequest<MusicKit.Album>()
        request.limit = limit
        return try? await request.response().items.map { ($0.title, $0.artistName, $0.artwork != nil) }
    }

    /// The first run's small read, in the play log (12-18, log only, to prove why it gave no
    /// covers): its albums, the usable covers, and the artworks' URL schemes and hosts, counted.
    /// No names, no IDs, no URLs. "first run small read: 29 albums, 0 covers (art: musickit 29)"
    static func firstRunArtLine(_ artworks: [Artwork?], covers: Int) -> String {
        var kinds: [String: Int] = [:]
        for artwork in artworks {
            var kind = "none"
            if let artwork {
                let url = artwork.url(width: 300, height: 300)
                kind = [url?.scheme?.lowercased(), url?.host?.hasSuffix("mzstatic.com") == true ? "mzstatic" : nil]
                    .compactMap { $0 }.joined(separator: " ")
                if kind.isEmpty { kind = "no url" }
            }
            kinds[kind, default: 0] += 1
        }
        let art = kinds.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
        return "first run small read: \(artworks.count) albums, \(covers) covers (art: \(art.isEmpty ? "-" : art))"
    }

    /// The library's artists (`MusicLibraryRequest<Artist>`, as the Music app's Library >
    /// Artists shows them), with every batch read, that have a song in the library albums.
    /// Throws when a read fails.
    static func artists() async throws -> [ClasifyCore.Playlist] {
        // #1423: a time limit, as the playlist list. The library albums below have their own.
        let all = try await limited(TimeLimit.artistList, "library artist list") {
            var batch = try await MusicLibraryRequest<MusicKit.Artist>().response().items
            var all = named("artists") { Array(batch) }
            while batch.hasNextBatch {
                guard let next = try await batch.nextBatch() else { throw AppleMusicReadError.noList }
                named("artists") { all += next }
                batch = next
            }
            return all
        }
        // Only artists with a song in the library albums, so that no artist opens on "No songs":
        // the request can give many more artists than those albums hold (CTO, 11-14).
        let albums = try await libraryAlbums()
        return named("artists") {
            var names = Set(albums.filter { !$0.songs.isEmpty }.compactMap { $0.album.artist })  // an empty album gives no artist
            for entry in albums { for song in entry.songs { names.insert(song.artistName) } }
            let list = all.filter { names.contains($0.name) }.map {
                ClasifyCore.Playlist(id: AppleMusicID.artistPrefix + $0.id.rawValue, name: $0.name, tracks: [])
            }
            artistNames = Dictionary(list.map { ($0.id, $0.name) }) { first, _ in first }
            return list
        }
    }

    /// The names of the artists that `artists()` read, by store ID.
    private static var artistNames: [String: String] = [:]

    /// The songs of a library list (card BN), as indexes into the library albums' songs, in
    /// list order. `Playlist.songsID`: all of them, in `Track.titleOrder`. An artist: the songs
    /// whose artist or album artist has the artist's name, in `Track.artistOrder`. The list
    /// screen and the player's queue both use this, so they always match. nil for an artist
    /// that the artists read can't find. Throws when the artists read fails.
    static func order(of list: String, in library: LibraryRead) async throws -> [Int]? {
        if list == ClasifyCore.Playlist.songsID { return await library.order.titles() }
        if artistNames[list] == nil { _ = try await artists() }  // after a relaunch or a library read again
        guard let name = artistNames[list] else { return nil }
        return await library.order.artist(name)
    }

    /// Store `Track`s for library albums, in order, each carrying its album.
    static func tracks(of albums: [LibraryAlbum], early: ListFirst.Early? = nil) async -> [ClasifyCore.Track] {
        var tracks = await self.tracks(named("album songs") { albums.flatMap { $0.songs } }, early: early)
        named("album songs") {
            var i = 0
            for entry in albums {
                for _ in entry.songs { tracks[i].album = entry.album; i += 1 }
            }
        }
        return tracks
    }

    /// The album list with every batch read (throws when that read fails), then each album's
    /// songs, at most 4 reads at a time. An album whose read fails is left out, so one bad
    /// album never loses the list. Not checked on a Mac: the speed with many albums (one read
    /// per album).
    private static func readLibrary() async throws -> [LibraryAlbum] {
        let started = ContinuousClock.now
        let reads = AlbumReads()
        // CLA-398: the album list has a time limit; at the limit the read fails, as a failed
        // request does (the list's error look, and Center reads again).
        reads.albums = try await limited(TimeLimit.albumList, "library album list") { try await albumList() }
        await withTaskGroup(of: Void.self) { group in
            for i in reads.albums.indices {
                if i >= 4 { _ = await group.next() }
                group.addTask { @Sendable @MainActor in await reads.read(i) }
            }
        }
        if reads.limitHit { throw TimeLimit.Hit(limit: TimeLimit.albumSongs) }  // CLA-398: the read fails
        return named("library albums") {
            var albums: [LibraryAlbum] = []
            for (i, album) in reads.albums.enumerated() {
                guard let songs = reads.songs[i] else { continue }
                let key = ClasifyCore.Album(id: AppleMusicID.albumPrefix + album.id.rawValue, name: album.title, artist: album.artistName)
                albums.append((key, inOrder(songs)))
            }
            PlayLog.shared.add("library read \(albums.count) of \(reads.albums.count) albums, "
                + "\(albums.reduce(0) { $0 + $1.songs.count }) songs, \(PlayLog.ms(since: started)) ms")  // CLA-230
            logAlbumYears(reads.albums)
            return albums
        }
    }

    /// The library's albums, every batch read (throws when one fails).
    private static func albumList() async throws -> [MusicKit.Album] {
        var batch = try await MusicLibraryRequest<MusicKit.Album>().response().items
        var albums = named("album list") { Array(batch) }
        while batch.hasNextBatch {
            guard let next = try await batch.nextBatch() else { throw AppleMusicReadError.noList }
            named("album list") { albums += next }
            batch = next
        }
        return albums
    }

    /// CLA-341: once per app run, on the iPhone only, the library albums counted by the year
    /// they were added. Uses the albums this read already holds: no extra request.
    private static var albumYearsLogged = false
    private static func logAlbumYears(_ albums: [MusicKit.Album]) {
        #if os(iOS)
        guard !albumYearsLogged, PlayLog.shared.isOn else { return }
        albumYearsLogged = true
        PlayLog.shared.add(AlbumYears.line(albums.map(\.libraryAddedDate)))
        #endif
    }

    /// The album reads of one library read, kept on the main actor while they run.
    @MainActor private final class AlbumReads {
        var albums: [MusicKit.Album] = []
        /// The songs of album `i`, when its read worked. Only the library's songs: a plain
        /// `with([.tracks])` can give a catalog album's other songs too.
        var songs: [Int: [Song]] = [:]
        /// CLA-398: an album's read hit its time limit: the whole read fails, and the albums not
        /// read yet are not asked (MusicKit does not answer).
        var limitHit = false

        func read(_ i: Int) async {
            guard !limitHit else { return }
            // One album that can't be read is left out, so it never loses the list.
            do {
                songs[i] = try await AppleMusicReads.limited(TimeLimit.albumSongs, "library album songs") {
                    try await AppleMusicReads.songs(in: self.albums[i].with([.tracks], preferredSource: .library).tracks)
                }
            } catch is TimeLimit.Hit {
                limitHit = true
            } catch {}
        }
    }

    /// CLA-398: `work` with a time limit. At the limit it writes one play log line (fixed words
    /// and ms only) and throws `TimeLimit.Hit`.
    static func limited<T>(_ limit: Duration, _ what: String, _ work: @escaping @MainActor () async throws -> T) async throws -> T {
        let started = ContinuousClock.now
        do {
            return try await TimeLimit.run(limit, work)
        } catch let hit as TimeLimit.Hit {
            PlayLog.shared.add("time limit hit: \(what), \(PlayLog.ms(since: started)) ms")
            throw hit
        }
    }

    /// CLA-223: the playlist reads of the merged Songs list, kept on the main actor while they run.
    @MainActor private final class PlaylistReads {
        var lists: [MusicKit.Playlist] = []
        /// The songs of playlist `i`, when its read worked.
        var songs: [Int: [Song]] = [:]

        func read(_ i: Int) async {
            // One playlist that can't be read is left out, so it never loses the list.
            songs[i] = try? await AppleMusicReads.songs(ofPlaylist: AppleMusicID.playlist(lists[i].id), playlist: lists[i])
        }
    }

    /// Songs in disc and track order, as `Album.songs` sorts them. Songs with no number keep
    /// their order, after the numbered ones of their disc.
    private static func inOrder(_ songs: [Song]) -> [Song] {
        let order = { (e: (offset: Int, element: Song)) in (e.element.discNumber ?? 1, e.element.trackNumber ?? Int.max, e.offset) }
        return songs.enumerated().sorted { order($0) < order($1) }.map(\.element)
    }

    /// Store `Track`s from MusicKit songs, with covers that `ArtworkLoader` can load. `early`:
    /// they do not wait for all the catalog covers (#1425).
    static func tracks(_ songs: [Song], early: ListFirst.Early? = nil) async -> [ClasifyCore.Track] {
        // Own cover first, then the catalog reads, then the iTunesLibrary item (macOS 27).
        let started = ContinuousClock.now  // song-start stall (log only): where the time goes
        let catalog = await catalogCovers(songs, early: early)
        let catalogMs = PlayLog.ms(since: started)
        var covers = catalog.covers
        let checking = ContinuousClock.now
        // First-run freezes and read steps (log only): the main-actor parts, between the awaits.
        var steps = ReadSteps("tracks", songs: songs.count)
        // Way A, PR 3: the cover check and the making run off the main thread.
        var off = ReadSteps("tracks", songs: songs.count)
        off.place = "off main"
        let known = covers
        let missing = await offMain(&off, "check") { songs.filter { cover($0.artwork) == nil && known[$0.id] == nil } }
        let checkMs = PlayLog.ms(since: checking)
        let more = await libraryCovers(missing)
        step(&steps, "cover merge") { covers.merge(more) { first, _ in first } }
        let making = ContinuousClock.now
        let base = outsideKeys, found = foundCatalogIDs, all = covers, unknown = catalog.unknown
        let (built, keys) = await offMain(&off, "make") {
            var keys = base
            keys.fellBack = []  // CTO on #1095: the songs with no picture in this read
            let made = songs.map {
                track($0, cover: all[$0.id], coverUnknown: unknown.contains($0.id), keys: &keys, found: found)
            }
            return (made, keys)
        }
        // CLA-333: the keys this build fixed join (none after a log out). A song with no picture
        // whose key another build fixed meanwhile gets that key, as a serial make gave it.
        let fixes = outsideKeys.take(keys, since: base)
        var made = built
        if !fixes.isEmpty {
            for i in songs.indices {
                if let key = fixes[songs[i].id.rawValue] { made[i].album?.id = AppleMusicID.albumPrefix + key }
            }
        }
        // Only for long lists (the library, the larger playlists), so short reads add no lines.
        if songs.count >= Self.timedTracks {
            PlayLog.shared.add("tracks made: \(songs.count) songs, catalog covers \(catalogMs) ms, own cover check \(checkMs) ms, "
                + "keys \(PlayLog.ms(since: making)) ms")
            PlayLog.shared.add(steps.line)
            PlayLog.shared.add(off.line)
        }
        return made
    }

    /// Way A, PR 3: runs `work` off the main thread; its time (with the hops) is a step of `steps`.
    static func offMain<T: Sendable>(_ steps: inout ReadSteps, _ name: String, _ work: @escaping @Sendable () -> T) async -> T {
        let start = ContinuousClock.now
        let value = await Task.detached(priority: .userInitiated, operation: work).value
        steps.add(name, since: start)
        return value
    }

    /// Read steps (log only, plan builder2/reads-off-main PR 0): times one main-actor step of a
    /// read, as a `reads:<name>` span and a part of `steps`.
    @discardableResult
    static func step<T>(_ steps: inout ReadSteps, _ name: String, _ work: () throws -> T) rethrows -> T {
        let start = ContinuousClock.now
        defer { steps.add(name, since: start) }
        return try MainWork.shared.measure("reads:" + name, work)
    }

    /// Stall names (log only, CTO 12-19): one main-actor part of a read between its awaits, as a
    /// `reads:<name>` span, so the slow-step and Cover Flow gap lines name it, not "main tasks".
    /// For the parts with no `ReadSteps` line. Off (the Mac, and the phone outside moves), it
    /// only runs `work`.
    @discardableResult
    static func named<T>(_ name: String, _ work: () throws -> T) rethrows -> T {
        try MainWork.shared.measure("reads:" + name, work)
    }

    /// Song-start stall (log only): the smallest list that gets a "tracks made" line.
    static let timedTracks = 100

    /// Covers from Apple's iTunesLibrary framework (`AppleMusicArt`) for library songs with no
    /// usable cover: opaque `LibraryCover` IDs that `ArtworkLoader` reads in memory.
    private static func libraryCovers(_ songs: [Song]) async -> [MusicItemID: Cover] {
        guard !songs.isEmpty else { return [:] }
        let keys = songs.map { (id: $0.id.rawValue, key: LibraryKey.of(title: $0.title, artist: $0.artistName, album: $0.albumTitle)) }
        let found = await Self.covers.covers(keys)
        var covers: [MusicItemID: Cover] = [:]
        for song in songs {
            guard let pid = found[song.id.rawValue] else { continue }
            covers[song.id] = Cover(
                small: LibraryCover.coverID(persistentID: pid, side: 300), large: LibraryCover.coverID(persistentID: pid, side: 640))
        }
        return covers
    }

    typealias Cover = CatalogCover

    /// The cover addresses of an Artwork that `CoverURL` allows, or nil:
    /// - its own URL, when that is https on `*.mzstatic.com` (catalog songs);
    /// - for a library song, whose URL is `musicKit://artwork/...` (build 188, macOS 27), the
    ///   https address in its `aat` query item, with any size template filled. Its `fat` item
    ///   (a local file) is never used: covers come only from Apple's image server.
    nonisolated static func cover(_ art: Artwork?) -> Cover? {
        guard let art else { return nil }
        func at(_ size: Int) -> String? {
            art.url(width: size, height: size).flatMap { CoverURL.artwork($0, size: size) }
        }
        guard let small = at(300) else { return nil }
        return Cover(small: small, large: at(640) ?? small)
    }

    /// CLA-230 (for CLA-235's playlist covers): one play log line about a library playlist: its
    /// name, its artwork's scheme and host only, and its play parameters' keys, with only whether
    /// "globalId" and "catalogId" start with "pl.". No other value.
    static func logLine(_ playlist: MusicKit.Playlist) -> String {
        var art = "none"
        if let artwork = playlist.artwork {
            let url = artwork.url(width: 300, height: 300)
            art = [url?.scheme, url?.host].compactMap { $0 }.joined(separator: " ")
            if art.isEmpty { art = "no url" }
        }
        var params = "no play parameters"
        if let p = playlist.playParameters, let data = try? JSONEncoder().encode(p),
           let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            params = json.keys.sorted().map { key in
                guard key == "globalId" || key == "catalogId" else { return key }
                return key + ((json[key] as? String)?.hasPrefix("pl.") == true ? "=pl." : "=other")
            }.joined(separator: ",")
        }
        return "playlist \(playlist.name): art \(art), params \(params)"
    }

    /// Catalog IDs that the ISRC reads found, by library song ID. The
    /// play parameters have no catalog ID on macOS 27 (build 188), so `catalogID(_:)` also looks here.
    private static var foundCatalogIDs: [MusicItemID: String] = [:]

    /// Covers from the catalog for library songs with no usable cover of their own: by their
    /// catalog ID when the play parameters have one, else by ISRC, 100 per read. An ISRC can
    /// name the same recording on several releases, so the release with the song's own album
    /// title wins, and only that one gives the song a catalog ID (`catalogID(_:)`). A
    /// failed read leaves those songs without a cover; the list is never lost.
    /// CLA-367 PR 3: a read that was skipped (no network) or failed after its tries cannot say
    /// whether its songs have a cover. Those with none found stay "unknown" (`Track.coverUnknown`),
    /// so they keep a cover ID known before. A read that answered says "no cover".
    /// #1425: `CatalogCoverReader` says what to ask and matches the answers.
    /// `early` (`ListFirst`): the answer after 1 s at the latest, the other covers after it.
    private static func catalogCovers(_ songs: [Song], early: ListFirst.Early? = nil) async -> (covers: [MusicItemID: Cover], unknown: Set<MusicItemID>) {
        let wanted = named("catalog keys") {
            songs.compactMap { song -> CatalogCoverReader.Song? in
                guard cover(song.artwork) == nil else { return nil }
                let key: CatalogKey
                if let id = catalogID(song) { key = .id(id) }
                else if let isrc = song.isrc, !isrc.isEmpty { key = .isrc(isrc) }
                else { return nil }
                return .init(id: song.id.rawValue, album: song.albumTitle, key: key)
            }
        }
        var asked = 0
        let saved: (String) -> Cover? = { id in
            savedCover?(AppleMusicID.songPrefix + id).map { Cover(small: $0.small, large: $0.large ?? $0.small) }
        }
        let found: CatalogCoverReader.Covers
        if let early {
            let read = await catalogReader.coversEarly(
                for: wanted, saved: saved, now: Dependencies.live.now(), wanted: early.wanted,
                ask: { await early.turn(); return await askCatalog($0) }, land: early.found)
            found = read.covers
            early.rest = read.rest
            asked = found.unknown.count
        } else {
            found = await catalogReader.covers(for: wanted, saved: saved, now: Dependencies.live.now()) {
                asked += $0.count
                return await askCatalog($0)
            }
        }
        if wanted.count >= timedTracks {
            PlayLog.shared.add("catalog covers: \(wanted.count) songs, \(asked) keys asked, the others known")
        }
        return named("catalog covers") {
            for (song, id) in found.catalogIDs where foundCatalogIDs[MusicItemID(song)] == nil { foundCatalogIDs[MusicItemID(song)] = id }
            return (Dictionary(uniqueKeysWithValues: found.covers.map { (MusicItemID($0.key), $0.value) }), Set(found.unknown.map { MusicItemID($0) }))
        }
    }

    /// The covers the catalog gave in this run (`CatalogCoverReader`), memory only.
    /// `AppleMusicLibrary.logOut` forgets them.
    static let catalogReader = CatalogCoverReader()
    /// A song's cover saved from the last launches, by store ID (`AppleMusicLibrary.rememberedCover`,
    /// the iPhone; the Mac saves none).
    static var savedCover: (@MainActor (String) -> (small: String, large: String?)?)?

    /// The quiet check of the known covers (`CatalogCoverReader.recheck`), after the lists show.
    /// True when a cover changed, so the lists must read again. Not without a network.
    static func recheckCovers() async -> Bool {
        let started = ContinuousClock.now
        let changed = await catalogReader.recheck(now: Dependencies.live.now, busy: { catalogReadsInFlight > 0 }) {
            await askCatalog($0, quiet: true)
        }
        PlayLog.shared.add("quiet cover check: \(changed) changed, \(PlayLog.ms(since: started)) ms"
            + (catalogReader.hasDue ? ", stopped before its end" : ""))
        return changed > 0
    }

    /// Catalog songs for keys of one kind, in plain values. `quiet`: for `recheckCovers`.
    private static func askCatalog(_ keys: [CatalogKey], quiet: Bool = false) async -> CatalogAnswer {
        let ids = keys.compactMap { if case .id(let id) = $0 { id } else { nil } }
        let recordings = keys.compactMap { if case .isrc(let isrc) = $0 { isrc } else { nil } }
        let read = ids.isEmpty
            ? await catalogRead(recordings, quiet: quiet) { MusicCatalogResourceRequest<Song>(matching: \.isrc, memberOf: $0) }
            : await catalogRead(ids, quiet: quiet) { MusicCatalogResourceRequest<Song>(matching: \.id, memberOf: $0.map { MusicItemID($0) }) }
        return named("catalog covers") {
            CatalogAnswer(songs: read.items.map {
                CatalogSong(id: $0.id.rawValue, isrc: $0.isrc, album: $0.albumTitle, cover: cover($0.artwork))
            }, complete: read.complete)
        }
    }

    /// CLA-220 (Jason, build 22: "Classical Concentration" showed the notes): a library playlist
    /// with no usable cover of its own, such as an Apple Music editorial playlist, whose artwork URL
    /// has no https address. Its play parameters name the catalog playlist it came from, and the
    /// catalog playlist's artwork is on Apple's image server. A playlist the user made has none,
    /// so it keeps the notes. 100 per read, like the songs.
    static func catalogCovers(_ playlists: [MusicKit.Playlist]) async -> [MusicItemID: Cover] {
        var byID: [String: [MusicItemID]] = [:]
        named("playlist catalog keys") {
            for playlist in playlists where cover(playlist.artwork) == nil {
                guard let params = playlist.playParameters, let data = try? JSONEncoder().encode(params),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let id = CatalogPlaylist.id(playParameters: json) else { continue }
                byID[id, default: []].append(playlist.id)
            }
        }
        // One try, no waits: the playlist list never waits for covers (CTO). A failed read gives no covers.
        // CLA-235: the API answer's artwork URL, not MusicKit's `Playlist`, whose catalog
        // artwork is a `musicKit://` URL that `CoverURL` rejects (build 29: 0 of 8).
        let templates = await catalogPlaylistTemplates(Array(byID.keys))
        var covers: [MusicItemID: Cover] = [:]
        for (id, template) in templates {
            let small = CoverURL.apple(template: template, size: 300)
            PlayLog.shared.add("catalog playlist cover: " + (small == nil ? "template rejected" : "ok"))  // no value
            guard let small else { continue }
            let art = Cover(small: small, large: CoverURL.apple(template: template, size: 640) ?? small)
            for playlist in byID[id] ?? [] { covers[playlist] = art }
        }
        if !byID.isEmpty {  // CLA-235
            let returned = Set(templates.keys)
            PlayLog.shared.add("playlist covers from catalog data: \(covers.count) of \(byID.values.joined().count) found, "
                + "\(byID.keys.filter { !returned.contains($0) }.count) catalog playlists with no artwork")
        }
        return covers
    }

    /// CLA-235: the cover templates of catalog playlists, by ID, from the Apple Music API
    /// (`MusicDataRequest`, Apple's MusicKit, signed with the app's own MusicKit token), 100 IDs
    /// per read, one try each. A failed read sets `missedCovers`, so a later library read tries
    /// again. Read-only.
    private static func catalogPlaylistTemplates(_ ids: [String]) async -> [String: String] {
        guard !ids.isEmpty else { return [:] }
        guard NetworkPathLog.shared.gate.mayAsk() else {  // CLA-367: the known covers stay (`playlistCovers`)
            PlayLog.shared.add("catalog playlist read \(ids.count) keys skipped: no network")
            return [:]
        }
        let started = ContinuousClock.now
        guard let storefront = try? await MusicDataRequest.currentCountryCode else {
            missedCovers = true
            PlayLog.shared.add("catalog playlist covers: no storefront")
            return [:]
        }
        var templates: [String: String] = [:], failed = 0
        for start in stride(from: 0, to: ids.count, by: 100) {
            var parts = URLComponents()
            parts.scheme = "https"
            parts.host = "api.music.apple.com"
            parts.path = "/v1/catalog/\(storefront)/playlists"
            parts.queryItems = [URLQueryItem(name: "ids", value: ids[start..<min(start + 100, ids.count)].joined(separator: ","))]
            guard let url = parts.url else { failed += 1; continue }
            do {
                let answer = try await MusicDataRequest(urlRequest: URLRequest(url: url)).response()
                named("playlist catalog answer") {
                    templates.merge(CatalogPlaylist.artworkTemplates(fromResponse: answer.data)) { a, _ in a }
                }
            } catch {
                failed += 1
            }
        }
        if failed > 0 { missedCovers = true }
        PlayLog.shared.add("catalog playlist read \(ids.count) keys: \(templates.count) with artwork"
            + (failed > 0 ? ", \(failed) reads failed" : "") + ", \(PlayLog.ms(since: started)) ms")
        return templates
    }

    /// CLA-235 (CTO: "Loading…" is Jason's main pain): `catalogCovers`, but the playlist list waits
    /// at most `limit`. CLA-246 (Jason OK 12:39 JST 12-13): a slow read keeps the covers of the
    /// last read (`playlistCovers`) and sets `missedCovers`, so the next library read tries again;
    /// its late answer is kept for that read. Before, a slow read gave no covers and wiped them.
    static func catalogCovers(_ playlists: [MusicKit.Playlist], limit: Duration) async -> [MusicItemID: Cover] {
        let generation = playlistCovers.generation  // a log out during the read drops its answer
        let answer = await withCheckedContinuation { (done: CheckedContinuation<[MusicItemID: Cover]?, Never>) in
            let once = Once(done, generation: generation)
            Task { once.finish(await catalogCovers(playlists)) }
            Task { try? await Task.sleep(for: limit); once.finish(nil) }
        }
        let byID = answer.map(byRawID)
        if let byID { playlistCovers.keep(byID, from: generation) }
        let covers = playlistCovers.covers(for: playlists.map(\.id.rawValue), answer: byID)
        if answer == nil { PlayLog.shared.add("playlist covers: time limit hit, \(covers.count) kept from the last read") }
        return Dictionary(uniqueKeysWithValues: covers.map { (MusicItemID($0.key), $0.value) })
    }

    /// CLA-246: the library playlists' last known covers, by playlist ID. Memory only;
    /// `AppleMusicLibrary.logOut` forgets them.
    static var playlistCovers = PlaylistCoverMemory<Cover>()

    private static func byRawID(_ covers: [MusicItemID: Cover]) -> [String: Cover] {
        Dictionary(uniqueKeysWithValues: covers.map { ($0.key.rawValue, $0.value) })
    }

    /// Whichever of the cover read and its time limit ends first answers. CLA-246: a read that
    /// ends after the limit goes into `playlistCovers`. Main actor, so both tasks can hold it.
    @MainActor private final class Once {
        private let done: CheckedContinuation<[MusicItemID: Cover]?, Never>
        private let generation: Int
        private var over = false
        init(_ done: CheckedContinuation<[MusicItemID: Cover]?, Never>, generation: Int) {
            self.done = done
            self.generation = generation
        }
        func finish(_ covers: [MusicItemID: Cover]?) {
            guard !over else {
                if let covers, let kept = playlistCovers.keep(byRawID(covers), from: generation) {
                    PlayLog.shared.add("late answer kept: \(kept)")
                }
                return
            }
            over = true
            if covers == nil { missedCovers = true }
            done.resume(returning: covers)
        }
    }

    /// Catalog songs for `values`, 100 per read. A read that throws tries again 2 times, after
    /// 1 s and 3 s (`Retry.catalogWaits`); after the first read that still fails, the later
    /// reads of this call try once only (`Retry.batches`). A failed read is skipped and sets
    /// `missedCovers` (CLA-202: covers that came only later). #1425: 4 reads at a time, or one at
    /// a time while another catalog read runs and after a read that Apple refused. `quiet`: one
    /// try, and a failed or skipped read asks for no reread (nothing is missing from the lists).
    private static func catalogRead<Item: FilterableMusicItem & Decodable & Sendable>(
        _ values: [String], quiet: Bool = false, _ request: @escaping @MainActor ([String]) -> MusicCatalogResourceRequest<Item>
    ) async -> (items: [Item], complete: Bool) {
        if quiet && NetworkPathLog.shared.gate.satisfied == false { return ([], false) }
        guard values.isEmpty || NetworkPathLog.shared.gate.mayAsk() else {  // CLA-367: no network, no tries
            PlayLog.shared.add("catalog read \(values.count) keys skipped: no network")
            return ([], false)
        }
        let batches = stride(from: 0, to: values.count, by: 100).map { Array(values[$0..<min($0 + 100, values.count)]) }
        let started = ContinuousClock.now
        let limitHit = LimitHit()  // CLA-398
        let atOnce = quiet || catalogReadsInFlight > 0 ? 1 : 4
        catalogReadsInFlight += 1  // CLA-321
        defer { catalogReadsInFlight -= 1 }
        let read = await Retry.batches(batches, atOnce: atOnce, waits: quiet ? [] : Retry.catalogWaits, tried: { index, tries in  // CLA-314
            if let line = Retry.batchLine(index: index, count: batches.count, tries: tries, kind: errorKind) {
                PlayLog.shared.add(line)
            }
        }) { batch in
            // CLA-398: a request with no answer counts as a failed try; the covers stay unknown.
            // After one, the later tries of this call fail at once: the catalog does not answer.
            if limitHit.yes { throw TimeLimit.Hit(limit: TimeLimit.catalogRequest) }
            do {
                return try await limited(TimeLimit.catalogRequest, "catalog read") { try await request(batch).response().items }
            } catch let hit as TimeLimit.Hit {
                limitHit.yes = true
                throw hit
            }
        }
        if read.failed && !quiet { missedCovers = true }
        if !batches.isEmpty {  // CLA-230
            PlayLog.shared.add("catalog read \(values.count) keys in \(batches.count) batches, \(atOnce) at a time: \(read.values.count) read"
                + (read.failed ? ", some failed" : "") + ", \(PlayLog.ms(since: started)) ms"
                + (NetworkPathLog.shared.gate.satisfied == nil ? ", network not known yet" : ""))  // CLA-367
        }
        return named("catalog answer") { (items: read.values.flatMap { Array($0) }, complete: !read.failed) }
    }

    /// A request of a `catalogRead` call hit its time limit (shared by its reads that run together).
    @MainActor private final class LimitHit { var yes = false }

    /// CLA-314: an error's kind for the play log: its NSError domain and code only, never its text.
    private static func errorKind(_ error: any Error) -> String {
        let ns = error as NSError
        return "\(ns.domain) \(ns.code)"
    }

    /// CLA-321: the catalog song reads (`catalogRead`) that run now, and (log only) when the
    /// library was last read again after a change (`AppleMusicLibrary.libraryChanged`).
    static var catalogReadsInFlight = 0
    static var lastReread: ContinuousClock.Instant?

    /// A catalog read failed after its tries, so some songs have no cover. The library reads
    /// it and sets it back to false (`AppleMusicLibrary.askRereadForCovers`).
    static var missedCovers = false

    /// CLA-333 (plan b): the outside album keys, fixed for the app run (`OutsideAlbumKeys`).
    static var outsideKeys = OutsideAlbumKeys()

    /// A store `Track` from a MusicKit song. The cover is the song's own (`cover(_:)`), or else
    /// `cover`, found in the catalog. The album ID is made from its title and a cover picture
    /// (CLA-333, `OutsideAlbumKeys`): its own, else its catalog cover's when that came from its
    /// own catalog entry, else the one it got before in this run, else its title and artist. A
    /// song has no album ID without one more read per song. "Its own catalog entry" is
    /// `catalogID(song) != nil`: the catalog ID in its play parameters, or the one an ISRC read
    /// matched by the same album title (`foundCatalogIDs`, set by `catalogCovers` before the
    /// keys are made). An ISRC read of another release gives a cover but no catalog ID.
    static func track(_ song: Song, cover catalog: Cover? = nil, coverUnknown: Bool = false) -> ClasifyCore.Track {
        track(song, cover: catalog, coverUnknown: coverUnknown, keys: &outsideKeys, found: foundCatalogIDs)
    }

    /// `track(_:cover:coverUnknown:)` on copies of `outsideKeys` and `foundCatalogIDs`, off the
    /// main thread (way A, PR 3). The caller joins `keys` back (`OutsideAlbumKeys.take`).
    nonisolated static func track(_ song: Song, cover catalog: Cover? = nil, coverUnknown: Bool = false,
                                  keys: inout OutsideAlbumKeys, found: [MusicItemID: String]) -> ClasifyCore.Track {
        let own = Self.cover(song.artwork)
        let art = own ?? catalog
        let album = song.albumTitle.map { title in
            let key = keys.key(song: song.id.rawValue, title: title, artist: song.artistName, own: own?.small,
                               catalog: catalog?.small, catalogExact: catalogID(song, found: found) != nil)
            return ClasifyCore.Album(id: AppleMusicID.albumPrefix + key, name: title, artist: song.artistName)
        }
        return ClasifyCore.Track(
            id: AppleMusicID.song(song.id), title: song.title, artist: song.artistName,
            duration: song.duration ?? 0, coverID: art?.small,
            album: album, disc: song.discNumber, number: song.trackNumber, largeCoverID: art?.large,
            coverUnknown: coverUnknown  // CLA-367 PR 3: the catalog read could not say
        )
    }
}

/// Library sync fix A: a list read that failed with no MusicKit error. It has no error number
/// for `failureStatus(of:)`: only MusicKit's own errors give one.
enum AppleMusicReadError: Error {
    /// MusicKit gave no list (no tracks, or no next batch where one was promised).
    case noList
    /// The library changed between two reads that must match.
    case changed
    /// The playlist is not in the library.
    case missing
}
