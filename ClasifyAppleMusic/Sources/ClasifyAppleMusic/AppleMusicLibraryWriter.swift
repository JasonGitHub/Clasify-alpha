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

    public func add(_ track: String) async -> LibraryAdd {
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
            let song = await self.song(track, itemID: itemID)
            step = "catalog id"
            var found: Song?
            var catalog = song.flatMap { AppleMusicReads.catalogID($0) }
            log.add("library add: catalog id from song \(catalog == nil ? "no" : "yes")")
            if catalog == nil, let isrc = song?.isrc, !isrc.isEmpty {
                step = "ISRC read"
                found = try await MusicCatalogResourceRequest<Song>(matching: \.isrc, equalTo: isrc).response().items.first
                catalog = found?.id.rawValue
                log.add("library add: catalog id by ISRC \(catalog == nil ? "no" : "yes")")
            }
            if catalog == nil, digits {
                step = "digit id read"
                found = try await MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: itemID).response().items.first
                catalog = found?.id.rawValue
                log.add("library add: digit id in catalog \(catalog == nil ? "no" : "yes")")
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
            log.add("library add: not in Songs, catalog id \(catalog == nil ? "no" : "yes")")
            guard let catalog else { return .failed }
            if found == nil {
                step = "catalog read"
                found = try await MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID(catalog)).response().items.first
            }
            guard let catalogSong = found else {
                log.add("library add: no catalog song")
                return .failed
            }
            step = "add"
            try await MusicLibrary.shared.add(catalogSong)
            log.add("library add: added")
            return .added
        } catch let error as MusicLibrary.Error {
            log.add("library add: \(step) error \(error), \(Self.describe(error))")
            if case .itemAlreadyAdded = error { return .alreadyIn }
            return .failed
        } catch {
            log.add("library add: \(step) error \(Self.describe(error))")
            let lost: Set<URLError.Code> = [.notConnectedToInternet, .networkConnectionLost, .timedOut, .dataNotAllowed]
            return (error as? URLError).map { lost.contains($0.code) } == true ? .offline : .failed
        }
    }

    /// CLA-302: the song to add, from where it is most likely found. First the song that the
    /// player's queue plays now, then the playlist reads that playback uses (a playlist-only
    /// song's ID may not be found by a song request, Codex on #812), last a song read. A failed
    /// song read is logged and gives nil: the add goes on with the ID alone.
    private func song(_ track: String, itemID: MusicItemID) async -> Song? {
        let log = PlayLog.shared
        if let entry = ApplicationMusicPlayer.shared.queue.currentEntry, case .song(let song) = entry.item, song.id == itemID {
            log.add("library add: song from the queue")
            return song
        }
        if let song = await AppleMusicReads.playlistSong(track) {
            log.add("library add: song from playlist reads")
            return song
        }
        do {
            let song = try await AppleMusicReads.song(track)
            log.add("library add: song read \(song == nil ? "none" : "yes")")
            return song
        } catch {
            log.add("library add: song read error \(Self.describe(error))")
            return nil
        }
    }

    /// One log line for an error: its full type, NSError domain and code.
    private static func describe(_ error: any Error) -> String {
        let ns = error as NSError
        return "\(String(reflecting: type(of: error))) \(ns.domain) \(ns.code)"
    }
}
#endif
