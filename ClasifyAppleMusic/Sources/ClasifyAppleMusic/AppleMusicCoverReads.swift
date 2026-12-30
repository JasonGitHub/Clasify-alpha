// MusicKit's request types are not Sendable in the macOS 15 SDK; this file uses them only on
// the main actor (as AppleMusicReads.swift, whose cover reads moved here unchanged).
import ClasifyCore
import Foundation
@preconcurrency import MusicKit

/// The cover reads of `AppleMusicReads`: library covers, catalog covers, playlist covers, and
/// the store `Track` made from a song with its cover.
extension AppleMusicReads {
    /// Covers from Apple's iTunesLibrary framework (`AppleMusicArt`) for library songs with no
    /// usable cover: opaque `LibraryCover` IDs that `ArtworkLoader` reads in memory.
    static func libraryCovers(_ songs: [Song]) async -> [MusicItemID: Cover] {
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

    /// #1453: a song as the phone's library is asked for it.
    nonisolated static func ownSong(_ song: Song) -> OwnCoverSong {
        .init(id: song.id.rawValue, key: LibraryKey.of(title: song.title, artist: song.artistName, album: song.albumTitle), title: song.title)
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
        return "playlist \(PlayLog.shared.playlist(AppleMusicID.playlist(playlist.id))): art \(art), params \(params)"
    }

    /// Catalog IDs that the ISRC reads found, by library song ID. The
    /// play parameters have no catalog ID on macOS 27 (build 188), so `catalogID(_:)` also looks here.
    static var foundCatalogIDs: [MusicItemID: String] = [:]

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
    static func catalogCovers(_ songs: [Song], early: ListFirst.Early? = nil) async -> (covers: [MusicItemID: Cover], unknown: Set<MusicItemID>) {
        let bare = named("catalog keys") { songs.filter { cover($0.artwork) == nil } }
        let wanted = named("catalog keys") {
            bare.compactMap { song -> CatalogCoverReader.Song? in
                let key: CatalogKey
                if let id = catalogID(song) { key = .id(id) }
                else if let isrc = song.isrc, !isrc.isEmpty { key = .isrc(isrc) }
                else { return nil }
                return .init(id: song.id.rawValue, album: song.albumTitle, key: key)
            }
        }
        // #1453: the songs with no server cover of their own, for the pictures stored with them.
        let mine = own.map { source in
            OwnCovers(songs: bare.map(\.id.rawValue)) { ids in
                let asked = Set(ids)
                // The keys only for these songs, off the main thread.
                return await source.find(await Task.detached { bare.filter { asked.contains($0.id.rawValue) }.map(ownSong) }.value)
            }
        }
        var asked = 0
        let found: CatalogCoverReader.Covers
        if let early {
            let read = await catalogReader.coversEarly(
                for: wanted, saved: { savedArt($0) }, now: Dependencies.live.now(), wanted: early.wanted, own: mine,
                ask: { await early.turn(); return await askCatalog($0) }, land: early.found)
            found = read.covers
            early.rest = read.rest
            asked = found.unknown.count
        } else {
            found = await catalogReader.covers(for: wanted, saved: { savedArt($0) }, now: Dependencies.live.now(), own: mine) {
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
    private static func savedArt(_ id: String) -> Cover? {
        savedCover?(AppleMusicID.songPrefix + id).map { Cover(small: $0.small, large: $0.large ?? $0.small) }
    }

    /// CLA-438: `tracks` gives `song` its server cover at once, with no ask of the catalog.
    static func coverKnown(_ song: Song) -> Bool {
        cover(song.artwork) != nil || catalogID(song).map {
            catalogReader.knows(.init(id: song.id.rawValue, album: song.albumTitle, key: .id($0)), saved: { savedArt($0) })
        } == true
    }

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
