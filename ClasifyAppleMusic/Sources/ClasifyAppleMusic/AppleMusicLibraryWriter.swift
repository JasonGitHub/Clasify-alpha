// MusicKit's request and item types are not Sendable in the SDK. This file uses them only on
// the main actor.
#if os(iOS)
import ClasifyCore
import Foundation
@preconcurrency import MusicKit

/// #809 (Jason 08:17 JST 12-14): adds the playing song to the Apple Music library, on the iPhone
/// only. This is the app's one library write (CLAUDE.md); the Mac never builds it.
///
/// A song is "in the library" when the library's Songs (`AppleMusicReads.libraryAlbums`) hold
/// it: by its own ID, or by the same catalog ID. A song that is only in a playlist is not in
/// Songs, so it is added. Every add is of the catalog song. Every step logs one line (CLA-302).
@MainActor
public final class AppleMusicLibraryWriter: LibraryWriter {
    public init() {}

    public func add(_ track: String, willAdd: @escaping @MainActor () -> Void) async -> LibraryAdd {
        let log = PlayLog.shared
        guard let itemID = AppleMusicID.itemID(track, prefix: AppleMusicID.songPrefix) else {
            log.add("library add: not an Apple Music song")
            return .failed
        }
        // CLA-302: a digits-only ID is not always a catalog ID (playlist-only songs on the
        // iPhone can have short digit IDs), so it counts as one only when the catalog finds it.
        let digits = itemID.rawValue.allSatisfy(\.isNumber)
        log.add("library add: \(digits ? "digit" : "other") id")
        var step = "song"
        do {
            let (song, readError) = await self.song(track)
            step = "catalog id"
            var found: Song?
            var catalog = song.flatMap { AppleMusicReads.catalogID($0) }
            log.add("library add: catalog id from song \(catalog == nil ? "no" : "yes")")
            // CLA-320 (build 101): a song played from an outside album is a catalog song that
            // the album's catalog read already gave: no check, so the toast comes at once.
            if catalog == nil, digits, let known = AppleMusicReads.catalogSongs.song(itemID.rawValue) {
                found = known
                catalog = known.id.rawValue
                log.add("library add: catalog song known, no check")
            }
            if catalog == nil, let isrc = song?.isrc, !isrc.isEmpty {
                step = "ISRC read"
                // One recording can be on several albums: the one with the song's album title
                // first, as `AppleMusicReads.catalogCovers`, else the first.
                let items = try await MusicCatalogResourceRequest<Song>(matching: \.isrc, equalTo: isrc).response().items
                let album = song?.albumTitle?.lowercased()
                let same = items.first { $0.albumTitle?.lowercased() == album }
                found = same ?? items.first
                catalog = found?.id.rawValue
                log.add("library add: catalog id by ISRC \(catalog == nil ? "no" : same == nil ? "yes, other album" : "yes")")
            }
            var softError = readError
            if catalog == nil, digits {
                // CLA-302 (build 81): this read failed for a short iPhone ID. A failure here no
                // longer ends the add: the Songs check still runs.
                do {
                    found = try await MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: itemID).response().items.first
                    catalog = found?.id.rawValue
                    log.add("library add: digit id in catalog \(catalog == nil ? "no" : "yes")")
                } catch {
                    log.add("library add: digit id read error \(Self.describe(error)), go on")
                    if softError == nil || Self.offline(error) { softError = error }  // an offline error wins (Codex P3 on #847)
                }
            }
            step = "Songs read"
            let songs = try await AppleMusicReads.libraryAlbums().flatMap(\.songs)
            if songs.contains(where: { $0.id == itemID }) {
                log.add("library add: in Songs by id")
                return .alreadyIn
            }
            if let catalog, songs.contains(where: { AppleMusicReads.catalogID($0) == catalog }) {
                log.add("library add: in Songs by catalog id")
                return .alreadyIn
            }
            // CLA-313 (build 87): the Songs list is read once a session, so a song added seconds
            // before is not in it yet. One added in this session is already in.
            if AppleMusicReads.added.contains(track: track, catalog: catalog) {
                log.add("library add: added in this session")
                return .alreadyIn
            }
            log.add("library add: not in Songs, catalog id \(catalog == nil ? "no" : "yes")")
            var fromSearch = false
            if catalog == nil, let song {
                // CLA-302 round 3 (build 86): a playlist-only song can carry no catalog ID and no
                // ISRC, and its digit ID is a library ID (404). The last step: the catalog search
                // by title and artist, with the album title when the song has one, and only the
                // same song (`CatalogSearchMatch`, as #846).
                step = "search"
                let album = !(song.albumTitle ?? "").isEmpty
                do {
                    let search = try await AppleMusicReads.searchSame(for: song, album: album)
                    log.add("library add: search \(search.found) found, \(search.sameTitleArtist) same title+artist"
                        + (album ? ", \(search.same.count) same album" : ", no album title"))
                    found = search.same.first
                    catalog = found?.id.rawValue
                } catch {
                    log.add("library add: search error \(Self.describe(error))")
                    return Self.offline(error) ? .offline : .failed
                }
                if let catalog, songs.contains(where: { AppleMusicReads.catalogID($0) == catalog }) {
                    log.add("library add: in Songs by catalog id (from search)")
                    return .alreadyIn
                }
                if let catalog, AppleMusicReads.added.contains(track: track, catalog: catalog) {
                    log.add("library add: added in this session (from search)")
                    return .alreadyIn
                }
                fromSearch = catalog != nil
            }
            // A read that failed offline, with no other way to the catalog ID, is offline.
            guard let catalog else { return Self.offline(softError) ? .offline : .failed }
            if found == nil {
                step = "catalog read"
                found = try await MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID(catalog)).response().items.first
            }
            guard let catalogSong = found else {
                log.add("library add: no catalog song")
                return .failed
            }
            step = "add"
            log.add("library add: toast before add")  // CLA-320
            willAdd()
            try await MusicLibrary.shared.add(catalogSong)
            AppleMusicReads.added.add(track: track, catalog: catalog)  // CLA-313: after the add returned
            AppleMusicReads.forgetMerged()  // song-start stall: the library has one song more
            log.add("library add: added\(fromSearch ? " (from search)" : "")")
            return .added
        } catch let error as MusicLibrary.Error {
            log.add("library add: \(step) error \(error), \(Self.describe(error))")
            if case .itemAlreadyAdded = error { return .alreadyIn }
            return .failed
        } catch {
            log.add("library add: \(step) error \(Self.describe(error))")
            return Self.offline(error) ? .offline : .failed
        }
    }

    /// CLA-302: the song to add, from where it is most likely found. First the song that the
    /// player's current entry plays (`AppleMusicReads.playing`), then the playlist reads that
    /// playback uses (a playlist-only song's ID may not be found by a song request, Codex on
    /// #812), last a song read. A failed song read is logged and gives no song and its error:
    /// the add goes on with the ID alone.
    private func song(_ track: String) async -> (Song?, (any Error)?) {
        let log = PlayLog.shared
        // CLA-302 (build 81): the entry's song can carry another ID than our track ID, so it is
        // taken by the poll's own match (`AppleMusicPlayer.storeID`), not by its ID.
        if let song = AppleMusicReads.playing.item(for: track) {
            log.add("library add: song from the playing entry, \(Self.facts(song))")
            return (song, nil)
        }
        log.add("library add: no playing entry song for this track")
        if let song = await AppleMusicReads.playlistSong(track) {
            log.add("library add: song from playlist reads, \(Self.facts(song))")
            return (song, nil)
        }
        let kept = await AppleMusicReads.playlistReadCount()
        log.add("library add: not in playlist reads (\(kept) playlists kept)")
        do {
            let song = try await AppleMusicReads.song(track)
            log.add("library add: song read \(song.map(Self.facts) ?? "none")")
            return (song, nil)
        } catch {
            log.add("library add: song read error \(Self.describe(error))")
            return (nil, error)
        }
    }

    /// True for an error that means the network is not there.
    private static func offline(_ error: (any Error)?) -> Bool {
        let lost: Set<URLError.Code> = [.notConnectedToInternet, .networkConnectionLost, .timedOut, .dataNotAllowed]
        return (error as? URLError).map { lost.contains($0.code) } == true
    }

    /// One log line for an error: the error itself (`String(reflecting:)`, its case and its
    /// fields), its text, and its NSError domain and code. MusicKit's texts hold no token or email.
    private static func describe(_ error: any Error) -> String {
        let ns = error as NSError
        return "\(String(reflecting: error)) | \(ns.localizedDescription) | \(ns.domain) \(ns.code)"
    }

    /// CLA-302: what a song carries for the add, never its name: its ID's kind (digits, i., l.
    /// or other), whether it has a catalog ID, and whether it has an ISRC.
    private static func facts(_ song: Song) -> String {
        let id = song.id.rawValue
        let kind = id.allSatisfy(\.isNumber) ? "digits" : id.hasPrefix("i.") ? "i." : id.hasPrefix("l.") ? "l." : "other"
        let catalog = AppleMusicReads.catalogID(song) != nil
        let isrc = song.isrc.map { !$0.isEmpty } ?? false
        let neither = !catalog && !isrc ? ", NEITHER catalog id NOR ISRC" : ""
        return "id \(kind), catalog id \(catalog ? "yes" : "no"), ISRC \(isrc ? "yes" : "no")\(neither)"
    }
}
#endif
