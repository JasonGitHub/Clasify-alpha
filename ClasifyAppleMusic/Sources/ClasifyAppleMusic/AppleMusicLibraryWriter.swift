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
/// Songs, so it is added. Every add is of the catalog song.
@MainActor
public final class AppleMusicLibraryWriter: LibraryWriter {
    public init() {}

    public func add(_ track: String) async -> LibraryAdd {
        let log = PlayLog.shared
        guard let itemID = AppleMusicID.itemID(track, prefix: AppleMusicID.songPrefix) else {
            log.add("library add: not an Apple Music song")
            return .failed
        }
        // A catalog ID is digits only; a library ID starts with "i." (not checked for every kind).
        let isCatalog = itemID.rawValue.allSatisfy(\.isNumber)
        log.add("library add: \(isCatalog ? "catalog" : "library") id")
        do {
            // First the playlist reads that playback uses (as `AppleMusicLibrary.track`): a
            // playlist-only song's library ID may not be found by a song request (Codex on #812).
            var song = await AppleMusicReads.playlistSong(track)
            if song == nil { song = try await AppleMusicReads.song(track) }
            let catalog = song.flatMap { AppleMusicReads.catalogID($0) } ?? (isCatalog ? itemID.rawValue : nil)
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
            let request = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID(catalog))
            guard let found = try await request.response().items.first else {
                log.add("library add: no catalog song")
                return .failed
            }
            try await MusicLibrary.shared.add(found)
            log.add("library add: added")
            return .added
        } catch let error as MusicLibrary.Error {
            log.add("library add: error \(error)")
            if case .itemAlreadyAdded = error { return .alreadyIn }
            return .failed
        } catch {
            log.add("library add: error \(type(of: error)) \((error as NSError).code)")
            let lost: Set<URLError.Code> = [.notConnectedToInternet, .networkConnectionLost, .timedOut, .dataNotAllowed]
            return (error as? URLError).map { lost.contains($0.code) } == true ? .offline : .failed
        }
    }
}
#endif
