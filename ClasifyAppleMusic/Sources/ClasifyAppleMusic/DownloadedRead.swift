#if os(iOS)
import ClasifyCore
import Foundation
@preconcurrency import MusicKit
import os

/// CLA-365 way A (Jason "Sure" 12-17), and Offline Mode (PR B, Jason "ok approved, build this"
/// 01:57 JST 12-18): reads which library songs, albums, playlists and artists are downloaded to
/// this iPhone (`includeOnlyDownloadedContent`, a local read), writes the `DownloadedLines`
/// lines, and gives the set to `onSet` (the store's `.downloadedRead`). Memory only. It changes
/// nothing in the library.
@MainActor public final class DownloadedRead {
    public static let shared = DownloadedRead()
    /// The downloaded songs' store IDs (`AppleMusicID.song`) from the last read that ended well.
    /// Memory only; never in a line.
    private var songs: Set<String>?
    /// CLA-365 PR B: each read's set (nil for a read that failed or timed out), with the
    /// session it started in (`AppState.offlineSession`), so the caller drops an old account's.
    public var onSet: ((DownloadedSet?, Int) -> Void)?
    private var running = false
    /// A read asked for while one ran (Codex on #980: the network went during the launch read).
    /// It runs once that read ends; a later ask takes its place.
    private var waiting: (why: DownloadedLines.Why, network: Bool?, session: Int)?
    /// #1292: the Simulator's fake music mode (`-FakeMusic`) only: a fixed set that stands in
    /// for the MusicKit read, so the real (empty) Simulator library never filters the fake
    /// lists. Set by `PhoneModel` in a Debug Simulator build in hand mode; nil in every other
    /// build and mode. Memory only, as the real read.
    public var stand: (@MainActor () -> DownloadedSet)?

    /// Starts one read off the main actor. While one runs, the ask waits and runs after it. It
    /// gives up after `DownloadedLines.timeout`; a read that ends later is not used.
    public func run(why: DownloadedLines.Why, network: Bool?, session: Int = 0) {
        guard !running else {
            waiting = (why, network, session)
            return
        }
        running = true
        let started = ContinuousClock.now
        Task {
            let outcome: Outcome
            if let stand { outcome = .stood(stand()) } else { outcome = await Self.readWithLimit() }
            if let set = outcome.set { songs = set.songs }
            PlayLog.shared.add(DownloadedLines.counts(songs: outcome.songs, albums: outcome.albums, playlists: outcome.playlists,
                                                      ms: PlayLog.ms(since: started), result: outcome.result,
                                                      why: why, network: network))
            if let set = outcome.set, let songs = outcome.songs {
                PlayLog.shared.add(DownloadedLines.ids(songs: songs, catalogIDs: outcome.catalogIDs, artists: outcome.artists,
                                                       artistNames: set.artistNames.count))
            }
            onSet?(outcome.set, session)
            running = false
            if let next = waiting {
                waiting = nil
                run(why: next.why, network: next.network, session: next.session)
            }
        }
    }

    /// Whether the song (a store ID) is in the last read's set; nil before a read gave one.
    /// A song from a playlist that has a catalog ID gives "no" even when its library copy is downloaded.
    public func downloaded(_ trackID: String) -> Bool? { songs.map { $0.contains(trackID) } }

    private struct Outcome: Sendable {
        var songs, albums, playlists, artists: Int?
        var catalogIDs = 0
        var set: DownloadedSet?
        var result: DownloadedLines.Result
        static func ended(_ result: DownloadedLines.Result) -> Outcome { Outcome(result: result) }
        /// The stand-in set (`stand`), counted as a read that ended well.
        static func stood(_ set: DownloadedSet) -> Outcome {
            Outcome(songs: set.songs.count, playlists: set.playlists.count, artists: set.artists.count, set: set, result: .ok)
        }
    }

    /// The read, or "timed out" when the limit comes first. MusicKit may not stop on a cancel, so
    /// the two race outside a task group (a group would wait for a read that hangs).
    private nonisolated static func readWithLimit() async -> Outcome {
        await withCheckedContinuation { (done: CheckedContinuation<Outcome, Never>) in
            let once = OSAllocatedUnfairLock<CheckedContinuation<Outcome, Never>?>(initialState: done)
            @Sendable func finish(_ outcome: Outcome) {
                once.withLock { waiting in
                    defer { waiting = nil }
                    return waiting
                }?.resume(returning: outcome)
            }
            let reading = Task.detached(priority: .utility) { finish(await Self.read()) }
            Task.detached(priority: .utility) {
                try? await Task.sleep(for: DownloadedLines.timeout)
                reading.cancel()
                finish(.ended(.timedOut))
            }
        }
    }

    /// The downloaded-only library reads, every batch. Only counts and IDs leave this function.
    /// A song is in the set by its library ID and, when it has one, its catalog ID: a playlist
    /// row can carry the catalog ID (CLA-365 plan s.1). Artists: by ID when MusicKit gives the
    /// downloaded artists, and by name from the songs (a failed artist read keeps the names).
    private nonisolated static func read() async -> Outcome {
        do {
            var songRequest = MusicLibraryRequest<Song>()
            songRequest.includeOnlyDownloadedContent = true
            let songs = try await all(songRequest.response().items)
            var albumRequest = MusicLibraryRequest<MusicKit.Album>()
            albumRequest.includeOnlyDownloadedContent = true
            let albums = try await all(albumRequest.response().items).count
            var listRequest = MusicLibraryRequest<MusicKit.Playlist>()
            listRequest.includeOnlyDownloadedContent = true
            let lists = try await all(listRequest.response().items)
            var artistRequest = MusicLibraryRequest<MusicKit.Artist>()
            artistRequest.includeOnlyDownloadedContent = true
            let artists = try? await all(artistRequest.response().items)
            var ids = Set(songs.map { AppleMusicID.song($0.id) })
            var catalogIDs = 0
            for song in songs {
                guard let catalog = playCatalogID(song) else { continue }
                catalogIDs += 1
                ids.insert(AppleMusicID.songPrefix + catalog)
            }
            let set = DownloadedSet(songs: ids, playlists: Set(lists.map { AppleMusicID.playlist($0.id) }),
                                    artists: Set((artists ?? []).map { AppleMusicID.artistPrefix + $0.id.rawValue }),
                                    artistNames: Set(songs.map(\.artistName)))
            return Outcome(songs: songs.count, albums: albums, playlists: lists.count, artists: artists?.count,
                           catalogIDs: catalogIDs, set: set, result: .ok)
        } catch {
            return .ended(.failed)
        }
    }

    /// The catalog ID in a song's play parameters (as `AppleMusicReads.catalogID`, without its
    /// main-actor ISRC fallback: this runs off the main actor).
    private nonisolated static func playCatalogID(_ song: Song) -> String? {
        guard let params = song.playParameters, let data = try? JSONEncoder().encode(params),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["catalogId"] as? String
    }

    private nonisolated static func all<Item: MusicItem>(_ first: MusicItemCollection<Item>) async throws -> [Item] {
        var batch = first
        var items = Array(batch)
        while batch.hasNextBatch, let next = try await batch.nextBatch() {
            items += next
            batch = next
        }
        return items
    }
}
#endif
