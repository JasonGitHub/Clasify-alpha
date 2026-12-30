import ClasifyCore
import Foundation
// MusicKit's request and item types are not Sendable in the macOS 15 SDK. This file uses them
// only on the main actor.
@preconcurrency import MusicKit

/// The user's Apple Music library, read with MusicKit (CLA-103). Read-only: it never calls a
/// MusicKit API that changes the library. Reads stay in memory for the session; nothing goes
/// to disk. MusicKit has no sign-in of its own: "log in" asks macOS for MusicKit access.
@MainActor
public final class AppleMusicLibrary: Library {
    /// Apple Music's own words, such as "Favorite Songs" for the list of favorited songs.
    public let words = LibraryWords.appleMusic
    public var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)?

    /// The reads of this session, done or running. A failed read leaves.
    private var listRead: Task<[ClasifyCore.Playlist], any Error>?
    private var trackReads: [String: Task<[ClasifyCore.Track], any Error>] = [:]
    /// Way A, PR 2: the All list's builds off the main thread, with the log out and newest-result guards.
    private let allBuilds = OffMainBuilds<ClasifyCore.MergedSongs.AllSongs>()
    /// Library sync fix A: the MusicKit error code of the newest failed read of each list (""
    /// is the playlist list, `AppState.artistsKey` the artists), for `use_error`, as Spotify
    /// does. A number only, never the message. Memory only.
    private var failures: [String: Int] = [:]

    public func failureStatus(of key: String) -> Int? { failures[key] }

    /// Keeps `error`'s code for `key`. Our own `AppleMusicReadError` has no MusicKit number.
    private func failed(_ key: String, _ error: any Error) {
        failures[key] = error is AppleMusicReadError ? nil : (error as NSError).code
    }
    /// Library covers, which a new read reads again (the Mac: `AppleMusicArt`).
    private let covers: any LibraryCovers

    /// #1453: the pictures stored with the songs (the iPhone; nil on the Mac).
    private let own: (any OwnCoverSource)?

    public init(covers: any LibraryCovers, own: (any OwnCoverSource)? = nil) {
        self.covers = covers
        self.own = own
        AppleMusicReads.own = own
    }

    /// CLA-202: called once, `Retry.rereadAfter` after a read whose catalog covers still failed
    /// after their tries. The app sends `.libraryStale`, so the shown lists read again through
    /// the usual reread and their covers fill with no user action. One ask per sign-in, never
    /// a loop.
    public var onRereadForCovers: (@MainActor () -> Void)?
    /// Build 131: the cover IDs remembered from the last launches (the iPhone), by song, for a
    /// playlist's song cover after a start with no network, and (#1425) for the songs' covers
    /// before Apple is asked. Nil: none.
    public var rememberedCover: (@MainActor (String) -> (small: String, large: String?)?)? {
        didSet { AppleMusicReads.savedCover = rememberedCover }
    }
    /// #1425 (`Features.listFirst`): the first library read gives its names before all its covers.
    public let listFirst = ListFirst()
    /// #1425: the quiet check of the known covers, one at a time.
    private var coverCheck: Task<Void, Never>?
    private var coverReread: Task<Void, Never>?
    private var coverRereadAsked = false

    /// After a read: when a catalog read failed (`AppleMusicReads.missedCovers`), asks for the
    /// one reread for covers, if it was not asked before.
    private func askRereadForCovers() {
        guard AppleMusicReads.missedCovers else { return }
        AppleMusicReads.missedCovers = false
        guard !coverRereadAsked else { return }
        coverRereadAsked = true
        coverReread = Task { [weak self] in
            await Retry.sleep(Retry.rereadAfter)
            guard !Task.isCancelled, let self else { return }
            // The read with missing covers is not fresh: Songs and each artist read the
            // library again too, not only sort the old read (`rereadLibrary(keepFresh:)`).
            self.libraryReadAt = nil
            self.onRereadForCovers?()
        }
    }

    /// #1425: after a read, the known covers that are due are asked again quietly
    /// (`CatalogCoverReader.recheckAfter` later, so the list shows first). Only when one changed,
    /// the shown lists read again, with the covers known by then.
    private func checkKnownCovers() {
        guard coverCheck == nil, AppleMusicReads.catalogReader.hasDue else { return }
        coverCheck = Task { [weak self] in
            await Retry.sleep(CatalogCoverReader.recheckAfter)
            guard !Task.isCancelled else { return }
            let changed = await AppleMusicReads.recheckCovers()
            guard !Task.isCancelled, let self else { return }
            self.coverCheck = nil
            guard changed else { return }
            self.libraryReadAt = nil  // Songs and each artist read the library again too
            self.onRereadForCovers?()
        }
    }

    /// CLA-367: the network came back after catalog asks were skipped (`NetworkGate`). The
    /// shown lists read again now, as the cover reread does, so the missing covers fill. Not
    /// limited to once per sign-in: it runs once per return of the network.
    public func networkBack() {
        PlayLog.shared.add("network back after skipped catalog reads: lists read again")
        backs += 1
        libraryReadAt = nil
        AppleMusicReads.forgetMerged()  // song-start stall: the reads from before build again
        onRereadForCovers?()
    }

    public func playlists() async -> [ClasifyCore.Playlist]? {
        let read = listRead ?? Task { try await Self.readPlaylists() }
        listRead = read
        do {
            let list = try await read.value
            failures[""] = nil
            askRereadForCovers()  // CLA-235: a playlist cover read that failed or ran late
            return await withSongCovers(list)
        } catch {
            if listRead == read { listRead = nil }
            failed("", error)
            return nil
        }
    }

    /// CLA-254 (Jason 16:32 JST 12-13): for Cover Flow, the cover of the first song with one, by
    /// playlist ID, for playlists with no own or catalog cover, such as "Purchased Music". Memory
    /// only. A read for each, started after the playlist list, through the shared song read.
    private var songCovers: [String: (small: String, large: String?)] = [:]
    private var songCoverReads: [String: Task<Void, Never>] = [:]
    /// The playlists whose song cover read has ended (with or without a cover).
    private var songCoverEnded: Set<String> = []
    /// A song cover that comes after the list stopped waiting asks for one reread (CLA-235's
    /// `onRereadForCovers`), once per sign-in.
    private var lateCovers = LateReadAsk()
    /// At most this many playlists read their songs for a cover, all at once, and the list waits
    /// for them at most `songCoverWait`.
    static let songCoverMax = 20
    static let songCoverWait = Duration.milliseconds(500)

    /// CLA-254: `list` with each playlist that has no cover of its own taking its first song's.
    private func withSongCovers(_ list: [ClasifyCore.Playlist]) async -> [ClasifyCore.Playlist] {
        let missing = list.filter { $0.coverID == nil }.prefix(Self.songCoverMax)
        guard !missing.isEmpty else { return list }
        for playlist in missing where songCoverReads[playlist.id] == nil {
            let id = playlist.id
            songCoverReads[id] = Task { [weak self] in
                guard let self else { return }
                let tracks = try? await self.readSettled(id)
                guard !Task.isCancelled else { return }  // a log out
                if let tracks {
                    // Build 130: offline the reread's songs come with no cover; keep the known one.
                    let remembered = self.rememberedCover
                    let serverFirst = self.own != nil  // #1453
                    let found = ClasifyCore.Playlist.songCover(tracks, known: nil, serverFirst: serverFirst, remembered: { remembered?($0) })
                    self.songCovers[id] = found ?? ClasifyCore.Playlist.songCover(tracks, known: self.songCovers[id], serverFirst: serverFirst)
                    self.songCoverEnded.insert(id)
                    PlayLog.shared.add("playlist \(PlayLog.shared.playlist(id)): " + (found != nil ? "cover from its first song"
                        : self.songCovers[id] != nil ? "cover kept from the last read" : "no song with a cover"))
                } else {
                    self.songCoverReads[id] = nil  // the next list read tries again
                }
                if self.lateCovers.readEnded(id, found: tracks != nil && self.songCovers[id] != nil) {
                    PlayLog.shared.add("playlist song covers came late: one reread")
                    self.onRereadForCovers?()
                }
            }
        }
        await Self.wait(for: missing.compactMap { songCoverReads[$0.id] }, atMost: Self.songCoverWait)
        lateCovers.waitEnded(stillReading: missing.map(\.id).filter { songCoverReads[$0] != nil && !songCoverEnded.contains($0) })
        return list.map { playlist in
            guard playlist.coverID == nil, let cover = songCovers[playlist.id] else { return playlist }
            var with = playlist
            with.coverID = cover.small
            with.largeCoverID = cover.large
            with.coverFromSong = true
            return with
        }
    }

    /// Waits until `reads` end or `limit` passes, whichever is first. The reads go on after it.
    /// (Not a task group: it would wait for its child that awaits a slow read, Codex on #761.)
    private static func wait(for reads: [Task<Void, Never>], atMost limit: Duration) async {
        guard !reads.isEmpty else { return }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            let once = WaitOnce(done)
            Task { for read in reads { await read.value }; once.finish() }
            Task { try? await Task.sleep(for: limit); once.finish() }
        }
    }

    /// Resumes `wait`'s continuation once: the first of the reads' end and the time limit.
    @MainActor private final class WaitOnce {
        private let done: CheckedContinuation<Void, Never>
        private var over = false
        init(_ done: CheckedContinuation<Void, Never>) { self.done = done }
        func finish() {
            guard !over else { return }
            over = true
            done.resume()
        }
    }

    public func tracks(of playlist: String) async -> [ClasifyCore.Track]? {
        let tracks = await read(playlist)
        if let tracks { onProgress?(playlist, tracks.count, tracks.count, Set(tracks.compactMap(\.album)).count) }
        return tracks
    }

    /// One list's read, shared while it runs and kept after it ends. A failed read leaves and
    /// keeps its error code for `failureStatus(of:)`.
    private func read(_ id: String) async -> [ClasifyCore.Track]? {
        do {
            let tracks: [ClasifyCore.Track]
            if id == ClasifyCore.Playlist.allSongsID {
                tracks = try await readAllSongs()
            } else if ClasifyCore.Album.isID(id) && id.contains(AppleMusicID.nameKeySeparator) {
                // CLA-250: an album that only playlist songs have: the whole album from the
                // catalog, as the player queues it (`outsideAlbum`), or else its playlist songs.
                // Each song carries this album, so the album's screens show one album.
                guard let songs = await AppleMusicReads.outsideAlbum(id) else { throw AppleMusicReadError.noList }
                let album = AppleMusicID.outsideAlbum(id)
                tracks = await AppleMusicReads.tracks(songs).map { var t = $0; t.album = album; return t }
            } else if ClasifyCore.Playlist.popularArtistBase(id) != nil {
                // CLA-259: an artist's popular songs from the catalog, or its own songs
                // (`popularArtist`), kept there, so the list and the queue match.
                guard let songs = await AppleMusicReads.popularArtist(id) else { throw AppleMusicReadError.noList }
                tracks = await AppleMusicReads.tracks(songs)
            } else if ClasifyCore.Playlist.outsideArtistName(id) != nil {
                // CLA-250 step E: an artist that only playlist songs have: its songs in the All
                // list, in the order the player queues them (`outsideArtist`). Not kept here: the
                // All list's reads are, so each open sorts the newest of them.
                let started = ContinuousClock.now  // song-start stall (log only)
                guard let songs = await AppleMusicReads.outsideArtist(id) else { throw AppleMusicReadError.noList }
                let songsMs = PlayLog.ms(since: started)
                let making = ContinuousClock.now
                tracks = await AppleMusicReads.tracks(songs)
                PlayLog.shared.add("outside artist list read: songs \(songsMs) ms, tracks \(PlayLog.ms(since: making)) ms")
            } else {
                tracks = try await readShared(id, namesFirst: true)
            }
            failures[id] = nil
            checkKnownCovers()  // here, so also after a library reread (`rereadLibrary`)
            return tracks
        } catch {
            failed(id, error)
            return nil
        }
    }

    /// `namesFirst` (#1425): the store asks, so a playlist's first read can give its names first.
    private func readShared(_ id: String, namesFirst: Bool = false) async throws -> [ClasifyCore.Track] {
        let read = trackReads[id] ?? Task { try await self.readList(id, namesFirst: namesFirst) }
        trackReads[id] = read
        do {
            return try await read.value
        } catch {
            if trackReads[id] == read { trackReads[id] = nil }
            throw error
        }
    }

    /// #1425: `readShared`, with every cover: when the names came first, the full read after them.
    private func readSettled(_ id: String) async throws -> [ClasifyCore.Track] {
        let tracks = try await readShared(id)
        return await listFirst.settled(id) ? try await readShared(id) : tracks
    }

    /// #1425: the first All read, names first, shared by the asks that come together.
    private var firstAll: Task<[ClasifyCore.Track], any Error>?

    private func readAllSongs() async throws -> [ClasifyCore.Track] {
        let all = ClasifyCore.Playlist.allSongsID
        guard listFirst.isOn else { return try await mergeAllSongs() }
        if listFirst.isFirst(all) {
            let read = firstAll ?? Task { try await self.readAllNamesFirst() }
            firstAll = read
            defer { if firstAll == read { firstAll = nil } }
            return try await read.value
        }
        await listFirst.settled(all)
        return try await mergeAllSongs()
    }

    /// #1425: the library's names, then the playlist songs that it does not have, merged as
    /// `mergeAllSongs` does, so the rows are the same. Their covers are asked in one read, after the
    /// library's, so no song is asked twice.
    private func readAllNamesFirst() async throws -> [ClasifyCore.Track] {
        let all = ClasifyCore.Playlist.allSongsID
        return try await listFirst.read(all, prefix: AppleMusicID.songPrefix, whole: true, after: ClasifyCore.Playlist.libraryID, names: { early in
            let own = try await self.readShared(ClasifyCore.Playlist.songsID)
            guard let lists = await self.playlists() else { throw AppleMusicReadError.noList }
            let songs = await AppleMusicReads.songs(ofPlaylists: lists.map(\.id), without: Set(own.map(\.id)))
            let others = await AppleMusicReads.tracks(songs, early: early)
            guard let built = await self.allBuilds.run(all, {
                ClasifyCore.MergedSongs.allSongs(library: own, playlists: [others])
            }) else { throw AppleMusicReadError.changed }  // a log out during the build
            return built.tracks
        }, full: { [weak self] in
            try? await self?.mergeAllSongs()
        }, settled: { [weak self] _ in self?.askRereadForCovers() })
    }

    /// CLA-223: the Songs setting All: the Songs list, then each playlist's songs, each song
    /// once (by ID), then in `Track.titleOrder`, as `AppleMusicReads.allSongs`, which the
    /// player plays, so the list and the queue match. Built each time from the kept reads, never
    /// kept itself, so a sync that adds or removes a playlist or a song shows in the next one. A
    /// playlist that can't be read is left out, so the rest still shows.
    private func mergeAllSongs() async throws -> [ClasifyCore.Track] {
        let started = ContinuousClock.now  // song-start stall (log only): where the time goes
        if listFirst.isOn { _ = try await readSettled(ClasifyCore.Playlist.libraryID) }  // #1425: the outside albums and the joins need every cover
        let all = try await readShared(ClasifyCore.Playlist.songsID)
        guard let lists = await playlists() else { throw AppleMusicReadError.noList }
        let songsMs = PlayLog.ms(since: started)
        let reading = ContinuousClock.now
        // Four playlists at a time, as the library's album reads, so many playlists load sooner.
        var reads = [[ClasifyCore.Track]?](repeating: nil, count: lists.count)
        await withTaskGroup(of: (Int, [ClasifyCore.Track]?).self) { group in
            for (i, list) in lists.enumerated() {
                if i >= 4, let done = await group.next() { reads[done.0] = done.1 }
                group.addTask { @Sendable @MainActor in (i, try? await self.readSettled(list.id)) }
            }
            for await done in group { reads[done.0] = done.1 }
        }
        let readsMs = PlayLog.ms(since: reading)
        // Way A, PR 2: merge, counts and order run off the main thread, on plain values.
        let building = ContinuousClock.now
        let library = all, listSongs = reads
        guard let built = await allBuilds.run(ClasifyCore.Playlist.allSongsID, {
            ClasifyCore.MergedSongs.allSongs(library: library, playlists: listSongs)
        }) else { throw AppleMusicReadError.changed }  // a log out during the build: its data is old
        PlayLog.shared.add("merged Songs list: \(built.seen) songs, \(reads.compactMap { $0 }.count) of \(lists.count) playlists read")  // CLA-230
        for line in built.lines { PlayLog.shared.add(line) }  // CLA-333, CLA-340: counts only
        PlayLog.shared.add("merged Songs list times: songs \(songsMs) ms, playlists \(readsMs) ms, "
            + "build \(PlayLog.ms(since: building)) ms off main")
        PlayLog.shared.add(built.steps.line)
        return built.tracks
    }

    /// Card BN: all library songs (`Playlist.songsID`) or one artist's songs are the library
    /// read's tracks in another order (`AppleMusicReads.order`), so their covers are read once.
    private func readList(_ id: String, namesFirst: Bool = false) async throws -> [ClasifyCore.Track] {
        guard id == ClasifyCore.Playlist.songsID || ClasifyCore.Playlist.isArtistID(id) else {
            let isLibrary = id == ClasifyCore.Playlist.libraryID
            if isLibrary { libraryReads += 1 }
            defer { if isLibrary { libraryReads -= 1 } }
            let started = backs
            let isPlaylist = id == ClasifyCore.Playlist.likedSongsID || id.hasPrefix(AppleMusicID.playlistPrefix)
            let tracks: [ClasifyCore.Track]
            if isLibrary && listFirst.isFirst(id) { tracks = try await readNamesFirst(id) }
            else if isPlaylist && namesFirst && listFirst.isFirst(id) { tracks = try await readPlaylistNamesFirst(id) }
            else { tracks = try await Self.readTracks(id) }
            askRereadForCovers()
            // A library read that ended well, and the network did not come back during it (CLA-367).
            if id == ClasifyCore.Playlist.libraryID && backs == started { libraryReadAt = .now }
            return tracks
        }
        let running = libraryReads > 0  // CLA-399 (log only): the library read still runs
        let all = try await readShared(ClasifyCore.Playlist.libraryID)
        let library = try await AppleMusicReads.library()
        guard all.count == library.albums.reduce(0, { $0 + $1.songs.count }) else { throw AppleMusicReadError.changed }  // the same library read
        let ordering = ContinuousClock.now
        guard let order = try await AppleMusicReads.order(of: id, in: library) else { throw AppleMusicReadError.missing }
        if PlayLog.shared.isOn {  // CLA-399 (log only): the parts of a half screen's cover wait
            HalfCoverClock.shared.library(id, .init(orderMs: PlayLog.ms(since: ordering), running: running, songs: all.count))
        }
        return order.map { all[$0] }
    }

    /// #1425: the first library read, names first. After its last cover the kept read is the full
    /// one, and Songs and the artists, sorted from the names, sort again at their next read.
    private func readNamesFirst(_ id: String) async throws -> [ClasifyCore.Track] {
        try await listFirst.read(id, prefix: AppleMusicID.songPrefix, names: { early in
            let albums = try await AppleMusicReads.libraryAlbums()
            return await AppleMusicReads.tracks(of: albums, early: early)
        }, full: {
            let albums = (try? await AppleMusicReads.libraryAlbums()) ?? []  // kept: no new library read
            return await AppleMusicReads.tracks(of: albums)
        }, settled: { [weak self] tracks in
            guard let self else { return }
            for id in self.trackReads.keys where id == ClasifyCore.Playlist.songsID || ClasifyCore.Playlist.isArtistID(id) {
                self.trackReads[id] = nil
            }
            self.trackReads[id] = Task { tracks }
            self.askRereadForCovers()
        })
    }

    /// #1425: the first read of a playlist or Favorite Songs, names first. After its last cover the
    /// kept read is the full one, unless it was forgotten meanwhile (`rereadPlaylists`).
    private func readPlaylistNamesFirst(_ id: String) async throws -> [ClasifyCore.Track] {
        let kept = KeptSongs(), mine = trackReads[id]
        return try await listFirst.read(id, prefix: AppleMusicID.songPrefix, whole: true, names: { early in
            kept.songs = try await AppleMusicReads.songs(ofList: id)
            return await AppleMusicReads.tracks(kept.songs, early: early)
        }, full: {
            await AppleMusicReads.tracks(kept.songs)
        }, settled: { [weak self] tracks in
            guard let self else { return }
            if let mine, self.trackReads[id] == mine { self.trackReads[id] = Task { tracks } }
            self.askRereadForCovers()
        })
    }
    @MainActor private final class KeptSongs { var songs: [Song] = [] }

    /// CLA-399 (log only): library reads (`Playlist.libraryID`) that run now.
    private var libraryReads = 0

    public func rereadPlaylists() async -> [ClasifyCore.Playlist]? {
        listRead = nil
        // CLA-254: read the song covers again, from new song reads (Codex on #761); the known
        // covers stay until then.
        for id in songCoverReads.keys {
            trackReads[id] = nil
            AppleMusicReads.forgetPlaylist(id)
        }
        songCoverReads = [:]
        songCoverEnded = []
        AppleMusicReads.forgetPlaylists(songs: false)
        await covers.forget()
        await own?.forget()
        return await playlists()
    }

    public func reread(_ playlist: String) async -> [ClasifyCore.Track]? {
        let library = ClasifyCore.Playlist.libraryID
        if playlist == ClasifyCore.Playlist.allSongsID {
            // CLA-377: asks that come together (library:all, an outside album, an outside
            // artist) share one run, so no ask clears the playlist reads under a running one.
            return await allReread.run({ await self.rereadAll() }, joined: {
                PlayLog.shared.add("all list reread: joined the running one")  // repeat work (log only)
            })
        }
        if let base = ClasifyCore.Playlist.popularArtistBase(playlist) {
            // CLA-259: the artist's own songs again first (they lead to the catalog artist and
            // are the fallback), then the catalog again.
            guard await reread(base) != nil else {
                failures[playlist] = failures[base]
                return nil
            }
            AppleMusicReads.forgetPopularArtist(playlist)
            return await tracks(of: playlist)
        }
        let outsideArtist = ClasifyCore.Playlist.outsideArtistName(playlist) != nil  // CLA-250 step E
        if outsideArtist || (ClasifyCore.Album.isID(playlist) && playlist.contains(AppleMusicID.nameKeySeparator)) {
            // CLA-250 (Codex on #756): an album that only playlist songs have comes from the All
            // list, so the All list and the playlists under it are read again first.
            PlayLog.shared.add("all list reread for an outside \(outsideArtist ? "artist" : "album")")  // repeat work (log only)
            guard await reread(ClasifyCore.Playlist.allSongsID) != nil else {
                failures[playlist] = failures[ClasifyCore.Playlist.allSongsID]
                return nil
            }
            trackReads[playlist] = nil
            if !outsideArtist { AppleMusicReads.forgetOutsideAlbum(playlist) }  // the catalog album too; the queue reads the same new one
            return await tracks(of: playlist)
        }
        guard playlist == library || playlist == ClasifyCore.Playlist.songsID || ClasifyCore.Playlist.isArtistID(playlist) else {
            // #1425: the first read ends first, also when its names still come, so it does not land over this one.
            if listFirst.isFirst(playlist) { _ = try? await trackReads[playlist]?.value }
            await listFirst.settled(playlist)
            listFirst.notFirst(playlist)
            trackReads[playlist] = nil
            AppleMusicReads.forgetPlaylist(playlist)
            await covers.forget()
            await own?.forget()
            return await tracks(of: playlist)
        }
        // Library sync fix C: Albums, Songs and each artist come from the library read, so an
        // old copy of any of them reads the library again, not only sorts the old read again.
        let read = await rereadLibrary(keepFresh: playlist != library)
        if playlist == library {
            if let read { onProgress?(library, read.count, read.count, Set(read.compactMap(\.album)).count) }
            return read
        }
        guard read != nil else {  // the library read failed: its number counts for this list too
            failures[playlist] = failures[library]
            return nil
        }
        trackReads[playlist] = nil  // sorted again from the new read
        return await tracks(of: playlist)
    }

    /// CLA-377: the running All list reread. All callers share it (`rereadAll`).
    private let allReread = SharedRun<[ClasifyCore.Track]>()

    /// CLA-223: the merged Songs list is built from Songs and each playlist, so all of them are
    /// read again (Songs keeps a library read younger than `libraryFresh`). Runs only inside
    /// `allReread`, so `failures` for the All list is set once for all that wait on it.
    private func rereadAll() async -> [ClasifyCore.Track]? {
        let all = ClasifyCore.Playlist.allSongsID
        _ = try? await firstAll?.value  // #1425: so no first read lands over this one
        await listFirst.settled()
        listFirst.notFirst(all)
        PlayLog.shared.add("all list reread: every playlist read again")  // repeat work (log only)
        guard await reread(ClasifyCore.Playlist.songsID) != nil else {
            failures[all] = failures[ClasifyCore.Playlist.songsID]
            return nil
        }
        listRead = nil
        for id in trackReads.keys where id.hasPrefix(AppleMusicID.playlistPrefix) { trackReads[id] = nil }
        AppleMusicReads.forgetPlaylists(songs: true)
        return await tracks(of: all)
    }

    /// The running library read again. All callers share it, so Albums, Songs and the artists
    /// opened together start one read, not one each. `libraryRereadID` tells a finished reread
    /// whether it is still the newest one (a sign-out and a new reread can come first).
    private var libraryReread: Task<[ClasifyCore.Track]?, Never>?
    private var libraryRereadID = 0
    /// When the newest library read (the first or a reread) ended well. A failed read keeps no
    /// time, so the next ask reads again.
    private var libraryReadAt: ContinuousClock.Instant?
    /// CLA-367 (Codex on #982): how many times the network came back (`networkBack`). A library
    /// read that started before a return may have skipped its catalog covers, so its end does
    /// not make it fresh: Songs and the artists then read the library again (no `keepFresh`
    /// reuse). Main actor only, like the reads, so start and end compare one counter.
    private var backs = 0
    /// For Songs and each artist, a library read younger than this is kept: they only sort it
    /// again. The same 120 s as the reducer's `staleAfter`, so 5 artists opened one after the
    /// other start one library read, not one each. Albums (`Playlist.libraryID`) always reads
    /// again: the reducer limits how often it asks, and the 30 s return-to-app check must show
    /// an album added in the Music app.
    private static let libraryFresh = Duration.seconds(120)

    /// Forgets the library read (with the albums, Songs and artists sorted from it, and the
    /// covers) and reads it again, or waits for the one that runs. With `keepFresh`, a read
    /// younger than `libraryFresh` is kept.
    private func rereadLibrary(keepFresh: Bool) async -> [ClasifyCore.Track]? {
        if let running = libraryReread { return await running.value }
        let library = ClasifyCore.Playlist.libraryID
        if keepFresh, let at = libraryReadAt, ContinuousClock.now - at < Self.libraryFresh { return await read(library) }
        libraryRereadID += 1
        let mine = libraryRereadID
        let reread = Task { () -> [ClasifyCore.Track]? in
            await self.listFirst.settled()  // #1425: else it asks again for the covers on their way
            self.trackReads[library] = nil
            AppleMusicReads.forgetLibrary()
            for id in self.trackReads.keys where ClasifyCore.Album.isID(id) || (ClasifyCore.Playlist.isHidden(id) && id != ClasifyCore.Playlist.likedSongsID) {
                self.trackReads[id] = nil
            }
            await self.covers.forget()
            await self.own?.forget()
            let tracks = await self.read(library)
            if self.libraryRereadID == mine { self.libraryReread = nil }
            return tracks
        }
        libraryReread = reread
        return await reread.value
    }

    /// Card BN: a new artists read each time, on the kept library read. The reducer asks once,
    /// then `rereadArtists` when an old copy opens.
    public func artists() async -> [ClasifyCore.Playlist]? {
        do {
            let list = try await AppleMusicReads.artists()
            failures[AppState.artistsKey] = nil
            return list
        } catch {
            failed(AppState.artistsKey, error)
            return nil
        }
    }

    /// Library sync fix D: the artists again, for an Artists screen with an old copy. They are
    /// the artists with a song in the library albums, so the library is read again first, by the
    /// same 120 s rule as Songs and each artist: a younger library read is kept.
    public func rereadArtists() async -> [ClasifyCore.Playlist]? {
        guard await rereadLibrary(keepFresh: true) != nil else {  // its number counts for the artists too
            failures[AppState.artistsKey] = failures[ClasifyCore.Playlist.libraryID]
            return nil
        }
        return await artists()
    }

    /// CLA-338: the last run's song, read alone: the library or the catalog by its ID, or the
    /// playlist reads (a playlist song that no read by ID knows, CLA-202), and only then its
    /// whole list, which also tells that it is gone. CLA-438: `ResumeSearch` says the order; the
    /// playlists are read with no wait for their covers.
    public func resumeSong(_ id: String, in list: String) async -> [ClasifyCore.Track]? {
        let start = ContinuousClock.now
        func done(_ how: String) { PlayLog.shared.add("resume spot: \(how) in \(PlayLog.ms(since: start)) ms") }  // no IDs
        // CLA-338: a song that answers under another ID (the Store keeps the saved ID). "Library
        // copy" = no https cover of its own, as library songs (a catalog song has one).
        func other(_ song: Song) {
            guard AppleMusicID.song(song.id) != id else { return }
            let copy = AppleMusicReads.cover(song.artwork) == nil ? "yes" : "no"
            PlayLog.shared.add("resume spot: the read answered under another ID, library copy \(copy)")  // no IDs
        }
        let search = ResumeSearch<Song>(
            library: { try await AppleMusicReads.librarySong(id) },
            catalog: { try await AppleMusicReads.catalogSong(id) },
            playlists: { await Self.playlists(for: list) },
            // The shared read, which the list's own read uses too, so no playlist is read twice.
            inPlaylist: {
                let song = (try? await AppleMusicReads.songs(ofPlaylist: $0))?.first { AppleMusicID.song($0.id) == id }
                return song.flatMap { AppleMusicReads.coverKnown($0) ? $0 : nil }
            },
            kept: { await AppleMusicReads.playlistSong(id) })
        let failed: Bool
        switch await search.find() {
        case .byID(let song):
            done("found by ID"); other(song); return await AppleMusicReads.tracks([song])
        case .inPlaylist(let song):
            done("found in a playlist read, \(search.asked) playlists asked,")
            return await AppleMusicReads.tracks([song])
        case .none(let error): failed = error
        }
        guard !list.isEmpty else { done(failed ? "read by ID failed" : "not found by ID"); return failed ? nil : [] }
        guard let all = await self.tracks(of: list) else { done("list read failed"); return nil }
        let found = all.filter { $0.id == id }
        done(found.isEmpty ? "not in its list" : "found in its list")
        return found
    }

    /// The playlists whose songs `list` shows: itself, or every one for the merged Songs list. None
    /// for a list that has other reads (Favorite Songs, an album, an artist).
    private static func playlists(for list: String) async -> [String] {
        if list.hasPrefix(AppleMusicID.playlistPrefix) { return [list] }
        guard list == ClasifyCore.Playlist.allSongsID, let all = try? await AppleMusicReads.libraryPlaylists() else { return [] }
        return FavoritesPlaylist.withoutFavorites(all, name: \.name).map { AppleMusicID.playlist($0.id) }
    }

    public func track(_ id: String) async -> ClasifyCore.Track? {
        // CLA-223: first the playlist reads that the merged Songs queue came from.
        var found = await AppleMusicReads.playlistSong(id)
        if found == nil { found = try? await AppleMusicReads.song(id) }
        guard let song = found else { return nil }
        let track = await AppleMusicReads.tracks([song]).first
        askRereadForCovers()
        return track
    }

    /// CLA-269: for the iPhone's account watch (`AccountCheck`), the library IDs of the oldest
    /// playlists and songs, read fresh, not through the shared reads. nil when a read fails.
    /// Oldest first by the date added (CTO on #782): MusicKit's default order is not promised
    /// to stay the same between two reads, and new items go to the end, so the oldest 50 change
    /// only when the user deletes them. A normal library then keeps shared keys.
    public func accountKeys() async -> Set<String>? {
        do {
            var lists = MusicLibraryRequest<MusicKit.Playlist>()
            lists.sort(by: \.libraryAddedDate, ascending: true)
            lists.limit = Self.accountKeyCount
            var songs = MusicLibraryRequest<Song>()
            songs.sort(by: \.libraryAddedDate, ascending: true)
            songs.limit = Self.accountKeyCount
            let playlists = try await lists.response().items
            let tracks = try await songs.response().items
            return Set(playlists.map { "p:" + $0.id.rawValue } + tracks.map { "s:" + $0.id.rawValue })
        } catch {
            let error = error as NSError
            PlayLog.shared.add("account watch: library read failed \(error.domain) \(error.code)")
            return nil
        }
    }
    static let accountKeyCount = 50

    /// CLA-274: the iPhone's library changed (a sync ended, or an edit on another device).
    /// Forgets the playlist list, each playlist's songs and the merged All list, so the next
    /// read, the `.libraryStale` reread or the next play start, asks MusicKit again. Running
    /// reads end for those that wait; the player's queue is not touched.
    public func libraryChanged() {
        AppleMusicReads.lastReread = .now  // CLA-321 (log only)
        AppleMusicReads.logPlaylistChange()  // repeat work (log only): before the reads are forgotten
        listRead = nil
        for id in trackReads.keys where id.hasPrefix(AppleMusicID.playlistPrefix) { trackReads[id] = nil }
        trackReads[ClasifyCore.Playlist.allSongsID] = nil
        allReread.changed()  // CLA-377: the next All reread starts a new run
        AppleMusicReads.forgetPlaylists(songs: true)
    }

    /// The iPhone first run's tiles: the first library albums' covers. `[]` when the read fails.
    public func firstRunCovers(limit: Int) async -> FirstRunSmallRead {
        (try? await AppleMusicReads.firstRunCovers(limit: limit)) ?? FirstRunSmallRead()
    }

    /// CLA-194: the sizes of the list and library reads go to `app_speed`.
    public func prefetch() async -> LibraryCount {
        async let list = playlists()
        async let library = tracks(of: ClasifyCore.Playlist.libraryID)  // Albums and setup read it
        let (lists, songs) = await (list, library)
        await listFirst.settled()  // #1425: most Favorite Songs are library songs
        _ = await tracks(of: ClasifyCore.Playlist.likedSongsID)
        return LibraryCount(playlists: lists, songs: songs)
    }

    /// The macOS prompt (card BM, change 258). macOS asks only once: after that, the answer
    /// comes back at once.
    public func logIn(page: String?) async -> LoginResult {  // no browser: `page` is for Spotify
        await Self.result(MusicAuthorization.request())
    }

    /// The macOS access prompt can't be closed from here.
    public func cancelLogIn() async {}

    /// A switch to Apple Music that macOS never asked about shows the prompt now (change 256).
    public func restoreSession() async -> LoginResult { await restoreSession(asking: true) }

    /// CLA-202: the launch's restore never asks. Not asked yet answers "not signed in", so a
    /// fresh iPhone stays on Hello and the prompt comes with the Hello press (the login).
    public func restoreSession(asking: Bool) async -> LoginResult {
        let status = MusicAuthorization.currentStatus
        guard status == .notDetermined else { return await Self.result(status) }
        return asking ? await Self.result(MusicAuthorization.request()) : .failed
    }

    /// No access: Access is off (258). No subscription: Not subscribed (259). A subscription
    /// check that fails lets the user in, so that a short network problem does not lock them
    /// out: the reads and plays then say what is wrong, and Settings stays reachable.
    private static func result(_ status: MusicAuthorization.Status) async -> LoginResult {
        guard status == .authorized else { return .denied }
        // CLA-398: a check with no answer acts as a failed check.
        guard let subscription = try? await AppleMusicReads.limited(TimeLimit.subscriptionCheck, "subscription check", {
            try await MusicSubscription.current
        }) else {
            PlayLog.shared.add("sign in: subscription check failed")  // CLA-253
            return .ok
        }
        PlayLog.shared.add("sign in: canPlayCatalogContent \(subscription.canPlayCatalogContent)")  // CLA-253
        return subscription.canPlayCatalogContent ? .ok : .notPremium
    }

    /// Only the user can take MusicKit access away, in System Settings. This forgets the reads.
    public func logOut() {
        allBuilds.reset()
        allReread.reset()  // CLA-377
        listRead = nil
        libraryReread = nil
        libraryReadAt = nil
        trackReads = [:]
        failures = [:]
        coverReread?.cancel()
        coverReread = nil
        coverRereadAsked = false
        coverCheck?.cancel()
        coverCheck = nil
        AppleMusicReads.catalogReader.forget()
        listFirst.forget()
        firstAll = nil
        songCoverReads.values.forEach { $0.cancel() }
        songCoverReads = [:]
        songCovers = [:]
        songCoverEnded = []
        lateCovers.forget()
        AppleMusicReads.missedCovers = false
        AppleMusicReads.forgetLibrary()
        AppleMusicReads.added.clear()  // CLA-313
        AppleMusicReads.forgetPlaylists(songs: true)
        AppleMusicReads.forgetOutsideAlbums()  // CLA-250 (Codex on #757)
        AppleMusicReads.playlistCovers.forget()  // CLA-246
        Task { await covers.forget(); await own?.forget() }
    }

    // MARK: - Reads

    /// The library playlists, without their songs. "Favorite Songs" shows as its own row.
    /// CLA-220: each keeps the cover that MusicKit gives it, for Cover Flow (`AppleMusicReads.cover`),
    /// or else the cover of the catalog playlist it came from (`AppleMusicReads.catalogCovers`).
    private static func readPlaylists() async throws -> [ClasifyCore.Playlist] {
        let all = try await AppleMusicReads.libraryPlaylists()
        let items = AppleMusicReads.named("playlist lines") {  // stall names (log only)
            // CLA-230: one line per playlist, at most 60, so the log keeps room for play lines.
            for item in all.prefix(60) { PlayLog.shared.add(AppleMusicReads.logLine(item)) }
            if all.count > 60 { PlayLog.shared.add("... and \(all.count - 60) more playlists") }
            return FavoritesPlaylist.withoutFavorites(all, name: \.name)  // CLA-200
        }
        let catalog = await AppleMusicReads.catalogCovers(items, limit: .seconds(2))  // CLA-235: never holds the list long
        let playlists = AppleMusicReads.named("playlists") {  // stall names (log only)
            items.map {
                let cover = AppleMusicReads.cover($0.artwork) ?? catalog[$0.id]
                return ClasifyCore.Playlist(id: AppleMusicID.playlist($0.id), name: $0.name, tracks: [],
                                            coverID: cover?.small, largeCoverID: cover?.large)
            }
        }
        // CLA-235: how many playlists go to the store with a cover.
        PlayLog.shared.add("playlists to the store: \(playlists.filter { $0.coverID != nil }.count) of "
            + "\(playlists.count) with a cover, \(catalog.count) from the catalog")
        return playlists
    }

    /// The songs of one playlist, of "Favorite Songs" for `Playlist.likedSongsID`, of the
    /// library's albums for `Playlist.libraryID`, or of one library album (`applemusic:album:`).
    /// Music videos are left out, as the player leaves them out.
    private static func readTracks(_ id: String) async throws -> [ClasifyCore.Track] {
        if id == ClasifyCore.Playlist.libraryID || ClasifyCore.Album.isID(id) {
            let albums = try await AppleMusicReads.libraryAlbums()
            return await AppleMusicReads.tracks(of: id == ClasifyCore.Playlist.libraryID ? albums : albums.filter { $0.album.id == id })
        }
        return await AppleMusicReads.tracks(try await AppleMusicReads.songs(ofList: id))
    }
}
