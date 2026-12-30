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
    /// #1453: the pictures stored with the songs (the iPhone). `AppleMusicLibrary` sets it.
    static var own: (any OwnCoverSource)?

    /// A song from the user's library, or else from the catalog. nil for an unknown ID, or a
    /// song that neither read found. Throws the first read's error when no read found it and a
    /// read failed, so "not found" and "could not read" stay apart (library sync fix A).
    static func song(_ id: String) async throws -> Song? {
        var failure: (any Error)?
        do { if let song = try await librarySong(id) { return song } } catch { failure = error }
        do { if let song = try await catalogSong(id) { return song } } catch { failure = failure ?? error }
        if let failure { throw failure }
        return nil
    }

    /// `song(_:)`'s two reads: the user's library, and the catalog (the network).
    static func librarySong(_ id: String) async throws -> Song? {
        guard let itemID = AppleMusicID.itemID(id, prefix: AppleMusicID.songPrefix) else { return nil }
        var library = MusicLibraryRequest<Song>()
        library.filter(matching: \.id, equalTo: itemID)
        return try await library.response().items.first
    }

    static func catalogSong(_ id: String) async throws -> Song? {
        guard let itemID = AppleMusicID.itemID(id, prefix: AppleMusicID.songPrefix) else { return nil }
        return try await MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: itemID).response().items.first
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

    static func mergedAll() async -> MergedForPlay? {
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
    nonisolated static func songs(in first: MusicItemCollection<MusicKit.Track>?) async throws -> [Song] {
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
    static var artistNames: [String: String] = [:]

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
        if let own, early?.rest == nil {  // #1453 (log only): all the covers are in
            var check: [OwnCoverSong] = [], i = 0
            for entry in albums where check.count < 3 {  // one song of each album
                if let song = entry.songs.first, let cover = tracks[i].coverID, !LibraryCover.isOne(cover) { check.append(ownSong(song)) }
                i += entry.songs.count
            }
            Task { [check] in await own.libraryRead(check: check) }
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
    static func inOrder(_ songs: [Song]) -> [Song] {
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
